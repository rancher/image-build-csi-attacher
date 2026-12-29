ARG GO_IMAGE=rancher/hardened-build-base:v1.26.12b2
ARG BCI_IMAGE=registry.suse.com/bci/bci-nano:16.0

# Image that provides cross compilation tooling.
FROM --platform=$BUILDPLATFORM rancher/mirrored-tonistiigi-xx:1.6.1 AS xx

FROM --platform=$BUILDPLATFORM ${GO_IMAGE} AS builder
# copy xx scripts to the build stage
COPY --from=xx / /
RUN apk add --no-cache file git

ARG PKG=github.com/kubernetes-csi/external-attacher
ARG TAG
RUN git clone --depth=1 https://${PKG}.git $GOPATH/src/${PKG}
WORKDIR $GOPATH/src/${PKG}
RUN git fetch --all --tags --prune
RUN git checkout tags/${TAG} -b ${TAG}
COPY go-mod-overrides ./go-mod-overrides
RUN go-mod-replacer -local ./go-mod-overrides

# cross-compilation setup
ARG TARGETPLATFORM
RUN xx-go --wrap && \
    GO_LDFLAGS="-s" GOFIPS140=v1.26.0 \
    go-build-static.sh -gcflags=-trimpath=${GOPATH}/src -o "/usr/local/bin/csi-attacher" ./cmd/csi-attacher
RUN xx-verify --static /usr/local/bin/csi-attacher
RUN go-assert-fips.sh /usr/local/bin/csi-attacher

# CSI Attacher Sidecar
FROM ${BCI_IMAGE} AS csi-attacher
LABEL org.opencontainers.image.description="CSI Attacher Sidecar"
COPY --from=builder /usr/local/bin/csi-attacher /csi-attacher
ENTRYPOINT ["/csi-attacher"]
