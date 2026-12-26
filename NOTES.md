# Những quyết định đang hoãn

Những thứ cố tình để ngoài phiên bản đầu của `gm-core`. Mỗi mục có lý do riêng; chỉ nhặt lên khi
xuất hiện nhu cầu cụ thể.

## Package `common/v1/dto` dùng chung

`KeysetPagination` hiện nằm trong `product/v1/dto/product.dto.proto`. Đây là ứng viên rõ ràng cho
`proto/common/v1/dto/common.dto.proto` để mọi service import.

Chưa làm vì: mới đúng một service migrate sang thì chẳng có gì để chia sẻ. Xem lại khi service thứ
hai xuất hiện và chỗ lặp trở thành thật.

## `buf lint`

`buf lint` sẽ ép bảng đặt tên trong `CLAUDE.md` bằng công cụ thay vì bằng review. Bố cục hiện tại
đã theo đúng category `STANDARD` của buf (thư mục trùng package, package có version).

Chưa làm: chỉ hữu ích khi gắn vào CI, mà ở đây chưa có CI.

## `make breaking` và `make check-gen` chạy trong CI

Hiện cả hai chạy tay trước khi merge, và `make breaking` chỉ là cảnh báo. Khi có CI hoặc service chạy
production thì gắn cả hai vào CI và biến `make breaking` thành bước chặn.

## Code sinh ra được commit (đã chốt, không phải hoãn)

Trước đây `*.pb.go` và `*.pb.gw.go` bị gitignore, vì bản từng commit đã lệch khỏi `.proto` làm
gm-product không build được. Nay commit trở lại vì tag phải chứa chúng: `go get` không chạy codegen.
Việc lệch do `make check-gen` bắt.

## Codegen được phép chạy ở đâu (đã chốt, không phải hoãn)

`buf` cố tình **không** được cài vào dev image của service, và `gm-product` cùng `gm-gateway` cố ý
**không** có target `gen-proto`. Trước đây cả hai đều ủy quyền về đây bằng
`$(MAKE) -C ../gm-core gen-proto`, và cả hai image đều mang protoc cùng bốn plugin `protoc-gen-*`
còn sót từ template `codebase-go-grpc` cũ. Tất cả đã bị gỡ.

Quy tắc giờ được ép bằng công cụ chứ không bằng thỏa thuận miệng: generate diễn ra trong repo này,
từ shell của host, và không ở đâu khác. Service chỉ nhận code đã sinh, qua `go.work` khi dev hoặc qua tag khi release.

Nếu sau này ai đó muốn lấy lại lối tắt, hãy thêm `buf` vào image chứ đừng thêm các plugin. Đưa
protoc trở lại sẽ tái tạo đúng tình trạng lệch version mà việc chuyển sang `buf` đã dẹp được.

## Local plugin thay cho remote plugin (đã chốt, không phải hoãn)

`buf.gen.yaml` từng dùng remote plugin trên Buf Schema Registry, và ghi chú cũ ở đây nói rằng chỉ
lần chạy đầu tiên của mỗi version plugin cần mạng. **Điều đó sai.** buf cache module và descriptor,
không cache kết quả gọi plugin: mỗi `buf generate` là một lần gửi `CodeGeneratorRequest` lên
registry. Chặn egress rồi chạy thì hỏng ngay lần nào cũng vậy, với
`Failure: the server hosted at that remote is unavailable.`

Nay ba generator chạy dưới dạng local plugin trỏ vào `bin/`, build từ tool directive trong
`tools/go.mod`. Đây không phải protoc quay lại: buf vẫn tự compile proto, chỉ khác là plugin chạy
tại máy. Cùng version thì output không khác một byte, verify bằng `diff -r` giữa `application/` đang
commit và một lần generate bằng plugin local.

Đánh đổi: version giờ nằm trong `tools/go.mod` chứ không nằm trong `buf.gen.yaml`, và
`buf generate` gõ tay từ thư mục con sẽ không tìm thấy plugin vì đường dẫn là tương đối so với gốc
repo. Đi qua `make gen-proto`.

## Commit `tools/vendor` cho môi trường không có egress

Một bản checkout hiện chỉ cần Go, nhưng lần `make gen-proto` đầu tiên trên mỗi máy vẫn cần mạng để
Go tải source của bốn tool về; sau đó module cache lo phần còn lại. Đo được: build lạnh bốn binary
khoảng 54 giây, build lại khi đã có cache khoảng nửa giây.

Muốn một máy chưa từng thấy internet cũng generate được thì chạy `go mod vendor` trong `tools/` và
commit cây vendor đó. Đã thử: với `GOPROXY=off` và egress bị chặn, build từ vendor rồi generate ra
đúng output.

Chưa làm vì giá là 62 MB và 4089 file Go trong repo, cộng việc mỗi lần bump một tool là một diff
kéo theo cả cây vendor. Repo chưa có yêu cầu air-gapped nào. Nhặt lên khi CI chạy trong môi trường
không có egress.

## Sinh OpenAPI

Chưa có `protoc-gen-openapiv2` ở đâu cả: không có trong `tools/go.mod`, cũng không nối vào
`gen-proto`. Thêm khi thực sự có người cần output swagger. Việc cần làm là thêm một dòng `tool` vào
`tools/go.mod`, một biến `PKG_` cùng binary tương ứng trong `Makefile`, và một khối `local:` trong
`buf.gen.yaml`.

## Chính sách deprecate ở mức field

Chưa có gì quy định một field được khai tử ra sao: `[deprecated = true]` trong một release, rồi
`reserved`. Viết ra lần đầu tiên có một field thật sự phải ra đi.

## Mã thành công khác `SUCCESS`

gm-gateway luôn trả `systemCode = SUCCESS (1)` cho response thành công. Khi nghiệp vụ cần mã thành
công riêng, cách dự kiến: service đặt gRPC header `x-system-code`, gateway đọc trong
`wrapSuccess`. Chưa làm vì chưa API nào cần.
