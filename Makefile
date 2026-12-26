# A fresh clone needs Go and nothing else. buf and the three code generators are
# pinned as tool dependencies in tools/go.mod, checksummed in tools/go.sum, and
# built into bin/ by the rules below; the first `make gen-proto` on a machine does
# that bootstrap on its own, and later runs skip it. Nothing is installed onto the
# host, and generating needs no network once bin/ exists.
#
# tools/ is a module of its own because those four tools drag in about a hundred
# dependencies. Declared in gm-core/go.mod they would land in the module graph of
# every service, since every service requires gm-core.
#
# The generators run as local plugins rather than remote ones. Remote plugins call
# the Buf Schema Registry on every single run, not just the first, so they make
# codegen depend on the network being up. Same pinned versions either way: the
# output is byte-identical.
BIN := bin

PKG_buf                     := github.com/bufbuild/buf/cmd/buf
PKG_protoc-gen-go           := google.golang.org/protobuf/cmd/protoc-gen-go
PKG_protoc-gen-go-grpc      := google.golang.org/grpc/cmd/protoc-gen-go-grpc
PKG_protoc-gen-grpc-gateway := github.com/grpc-ecosystem/grpc-gateway/v2/protoc-gen-grpc-gateway

TOOLS := $(BIN)/buf $(BIN)/protoc-gen-go $(BIN)/protoc-gen-go-grpc $(BIN)/protoc-gen-grpc-gateway

# Stem of the target is the binary name; PKG_<name> maps it to the package to
# build. Rebuilds when the pinned versions change, because both go.mod and go.sum
# are prerequisites.
$(BIN)/%: tools/go.mod tools/go.sum
	@mkdir -p $(BIN)
	cd tools && GOWORK=off go build -o ../$@ $(PKG_$*)

tools: $(TOOLS)

# The input is `proto`, not `.`, so third_party/ stays an import root and never
# becomes a generation target. buf.yaml is what makes both visible as one workspace.
gen-proto: $(TOOLS)
	./$(BIN)/buf generate proto

# Generated code is committed, because `go get` ships only what is in the tag. This
# is what keeps it honest: regenerate from scratch, then fail on any difference,
# any leftover from a deleted .proto, and any generated file not yet added to git.
check-gen: $(TOOLS)
	find application -name '*.pb.go' -delete -o -name '*.pb.gw.go' -delete
	./$(BIN)/buf generate proto
	@git diff --exit-code --stat -- application && \
	untracked="$$(git ls-files --others --exclude-standard -- application)" && \
	if [ -n "$$untracked" ]; then echo "check-gen: file sinh ra chưa git add:"; echo "$$untracked"; exit 1; fi

# Compare proto/ with a git ref, the nearest tag unless AGAINST=<ref> is given.
# `git archive` rather than buf's own git input: in a worktree .git is a file.
breaking: $(BIN)/buf
	@against="$(AGAINST)"; \
	[ -n "$$against" ] || against="$$(git describe --tags --abbrev=0 2>/dev/null)" || \
		{ echo "breaking: chưa có tag, bỏ qua"; exit 0; }; \
	git rev-parse --quiet --verify "$$against^{commit}" >/dev/null || { echo "breaking: không có ref $$against"; exit 1; }; \
	echo "breaking: so với $$against"; \
	git archive "$$against" | ./$(BIN)/buf breaking proto --against '-#format=tar,subdir=proto' || \
		{ echo "breaking: có thay đổi phá tương thích. Còn v0.x thì được phép, nhưng phải tăng minor khi gắn tag."; exit 1; }

mod:
	go mod tidy

build:
	go build ./...

# golangci-lint pin theo version, chạy qua `go run` nên không cài gì lên máy.
# Không nằm trong tools/ vì nó cần go >= 1.26, còn mọi module giữ go 1.24.0.
# Config ở .golangci.yml; lint toàn repo.
GOLANGCI_LINT := go run github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v2.14.0

fmt:
	$(GOLANGCI_LINT) fmt ./...

lint:
	$(GOLANGCI_LINT) run ./...

test:
	go test ./...

verify: lint build

.PHONY: tools gen-proto check-gen breaking mod build fmt lint test verify
