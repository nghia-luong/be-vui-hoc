#!/bin/bash
# Thử tạo máy ảo Always Free (Ampere A1) trên Oracle Cloud cho đến khi thành công.
# Dùng được trong Oracle Cloud Shell hoặc trong GitHub Actions (.github/workflows/oracle-create-vm.yml).
#
# Không bao giờ tạo trùng: nếu đã có máy tên $VM_NAME (chưa bị xóa) thì dừng ngay.
# Máy mới tự cài server giọng đọc bằng install.sh (cloud-init).
#
# Biến môi trường (đều có mặc định):
#   VM_NAME      tên máy           (text-to-speed)
#   VCN_NAME     tên mạng có sẵn   (text-to-speed-vcn), tạo bằng VCN Wizard "Create VCN with Internet Connectivity"
#   WAIT         giây giữa 2 lần thử (300)
#   MAX_MINUTES  dừng sau bấy nhiêu phút nếu chưa được (0 = không giới hạn)
#   SIZES        cấu hình thử lần lượt, "OCPU:GB" cách nhau dấu cách ("2:12 1:6")
#
# Mã thoát: 0 = đã có máy (vừa tạo hoặc có từ trước), 2 = hết thời gian mà chưa tạo được, 1 = lỗi cần người xem.
# Khi thành công, ghi IP công khai vào file $RESULT_FILE (mặc định ./oracle-vm.txt).

export TZ=Asia/Ho_Chi_Minh
VM_NAME="${VM_NAME:-text-to-speed}"
VCN_NAME="${VCN_NAME:-text-to-speed-vcn}"
WAIT="${WAIT:-300}"
MAX_MINUTES="${MAX_MINUTES:-0}"
SIZES="${SIZES:-2:12 1:6}"
RESULT_FILE="${RESULT_FILE:-oracle-vm.txt}"
log() { echo "$(date '+%d/%m %H:%M') $*"; }

T="${OCI_TENANCY:-$(sed -n 's/^tenancy *= *//p' ~/.oci/config 2>/dev/null | head -1)}"
[ -z "$T" ] && { echo "Không tìm thấy tenancy OCID (OCI_TENANCY hoặc ~/.oci/config)."; exit 1; }

log "Đang tìm thông tin tài khoản..."
AD=$(oci iam availability-domain list --compartment-id "$T" --query 'data[0].name' --raw-output) || { echo "Không gọi được Oracle API. Kiểm tra khóa API."; exit 1; }
VCN=$(oci network vcn list --compartment-id "$T" --display-name "$VCN_NAME" --lifecycle-state AVAILABLE --query 'data[0].id' --raw-output)
[ -z "$VCN" ] && { echo "Không thấy mạng $VCN_NAME. Hãy tạo bằng VCN Wizard (Create VCN with Internet Connectivity)."; exit 1; }
SUBNET=$(oci network subnet list --compartment-id "$T" --vcn-id "$VCN" --query 'data[?"prohibit-public-ip-on-vnic"==`false`] | [0].id' --raw-output)
[ -z "$SUBNET" ] && { echo "Mạng $VCN_NAME chưa có public subnet."; exit 1; }
IMAGE=$(oci compute image list --compartment-id "$T" --operating-system "Canonical Ubuntu" --operating-system-version "24.04" \
  --shape VM.Standard.A1.Flex --sort-by TIMECREATED --sort-order DESC --query 'data[0].id' --raw-output)
[ -z "$IMAGE" ] && { echo "Không tìm thấy image Ubuntu 24.04 cho ARM."; exit 1; }
[ -f ~/.ssh/id_rsa.pub ] || { mkdir -p ~/.ssh; ssh-keygen -t rsa -b 4096 -N "" -f ~/.ssh/id_rsa -q; }
CI=$(mktemp)
printf '#!/bin/bash\ncurl -fsSL https://raw.githubusercontent.com/nghia-luong/be-vui-hoc/main/tts/server/deploy/install.sh | bash\n' > "$CI"
log "Vùng: $AD"

existing() {
  oci compute instance list --compartment-id "$T" --display-name "$VM_NAME" \
    --query 'data[?"lifecycle-state"!=`TERMINATED` && "lifecycle-state"!=`TERMINATING`] | [0].id' --raw-output 2>/dev/null
}

finish() { # $1 = instance OCID
  log "Đang đợi máy khởi động để lấy IP..."
  for _ in $(seq 1 40); do
    st=$(oci compute instance get --instance-id "$1" --query 'data."lifecycle-state"' --raw-output 2>/dev/null)
    [ "$st" = "RUNNING" ] && break; sleep 15
  done
  IP=$(oci compute instance list-vnics --instance-id "$1" --query 'data[0]."public-ip"' --raw-output 2>/dev/null)
  echo "$IP" > "$RESULT_FILE"
  log "Máy $VM_NAME: trạng thái ${st:-?}, IP công khai: ${IP:-chưa có}"
  [ -n "$IP" ] && log "Địa chỉ server giọng đọc (sau khoảng 15-20 phút cài đặt): https://${IP//./-}.sslip.io"
  exit 0
}

START=$(date +%s); n=0
while true; do
  n=$((n+1))
  id=$(existing)
  if [ -n "$id" ] && [ "$id" != "null" ]; then log "Đã có máy $VM_NAME, không tạo thêm."; finish "$id"; fi
  for s in $SIZES; do
    ocpu=${s%%:*}; mem=${s##*:}
    log "Lần $n: thử $ocpu OCPU, $mem GB..."
    out=$(oci compute instance launch --compartment-id "$T" --availability-domain "$AD" --display-name "$VM_NAME" \
      --shape VM.Standard.A1.Flex --shape-config "{\"ocpus\":$ocpu,\"memoryInGBs\":$mem}" \
      --image-id "$IMAGE" --subnet-id "$SUBNET" --assign-public-ip true \
      --ssh-authorized-keys-file ~/.ssh/id_rsa.pub --user-data-file "$CI" 2>&1)
    if echo "$out" | grep -q '"lifecycle-state"'; then
      log "THÀNH CÔNG! Đã tạo máy $VM_NAME ($ocpu OCPU, $mem GB)."
      sleep 10; finish "$(existing)"
    elif echo "$out" | grep -qi 'capacity'; then
      log "   Hết máy trống."
    elif echo "$out" | grep -qi 'TooManyRequests\|Too many requests'; then
      log "   Oracle tạm chặn vì gọi nhiều, đợi thêm 10 phút."; sleep 600; break
    elif echo "$out" | grep -qi 'LimitExceeded'; then
      log "   Vượt hạn mức miễn phí (có thể đã có máy ARM khác). Dừng lại."; echo "$out" | tail -5; exit 1
    else
      log "   Lỗi khác, dừng lại:"; echo "$out" | tail -15; exit 1
    fi
    sleep 20
  done
  if [ "$MAX_MINUTES" -gt 0 ] && [ $(( ($(date +%s) - START) / 60 + WAIT / 60 )) -ge "$MAX_MINUTES" ]; then
    log "Hết $MAX_MINUTES phút mà chưa tạo được, lần chạy sau sẽ thử tiếp."; exit 2
  fi
  sleep "$WAIT"
done
