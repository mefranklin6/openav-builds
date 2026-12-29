# syntax=docker/dockerfile:1
# Builds one Dartmouth-OpenAV device driver against the OpenAPI framework fork.
#
# Build context: a checkout of github.com/Dartmouth-OpenAV/microservice-<device>, with the
# framework fork checked out (without its .git) at source/microservice-framework.
#
#   docker build -f Dockerfile --build-arg DRIVER=microservice-pjlink <driver checkout>
#
# Targets:
#   distroless (default)  static binary on gcr.io/distroless/static, running as nonroot
#   alpine                for drivers that run system tools; APK_PACKAGES lists them

ARG GO_VERSION=1
FROM golang:${GO_VERSION} AS builder
ARG DRIVER
RUN test -n "$DRIVER" || (echo "pass --build-arg DRIVER=microservice-<device>" && false)

ENV CGO_ENABLED=0
WORKDIR /work
COPY . .

# The framework and the driver have no go.mod files of their own; create them the way the
# Dartmouth Dockerfiles do.
WORKDIR /work/source/microservice-framework
RUN rm -f go.mod go.sum && go mod init github.com/Dartmouth-OpenAV/microservice-framework && go mod tidy

WORKDIR /work
RUN go mod init github.com/Dartmouth-OpenAV/${DRIVER} \
    && go mod edit -replace github.com/Dartmouth-OpenAV/microservice-framework=./source/microservice-framework \
    && go mod tidy

# Run the driver's own tests when it has any.
RUN if ls source/*_test.go >/dev/null 2>&1; then go vet ./source && go test ./source; fi

# timetzdata embeds time zones, so log timestamps work without tzdata in the image.
RUN go build -tags timetzdata -trimpath -ldflags="-s -w" -o /out/microservice ./source

# Keep the GPL license texts with the binary.
RUN mkdir -p /out/licenses/driver /out/licenses/framework \
    && (cp LICENSE* README* /out/licenses/driver/ 2>/dev/null || true) \
    && (cp source/microservice-framework/LICENSE* /out/licenses/framework/ 2>/dev/null || true)


FROM alpine:3 AS alpine
ARG APK_PACKAGES=""
RUN apk add --no-cache ca-certificates ${APK_PACKAGES} \
    && adduser -D -H -u 65532 nonroot
COPY --from=builder /out/microservice /microservice
COPY --from=builder /out/licenses /licenses
EXPOSE 80
USER nonroot
ENTRYPOINT ["/microservice"]


FROM gcr.io/distroless/static:nonroot AS distroless
COPY --from=builder /out/microservice /microservice
COPY --from=builder /out/licenses /licenses
EXPOSE 80
USER nonroot
ENTRYPOINT ["/microservice"]
