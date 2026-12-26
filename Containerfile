ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite-dx
ARG BASE_TAG=stable
ARG IMAGE_NAME=cosmically-bazzite-dx
ARG IMAGE_VARIANT=desktop

FROM ${BASE_IMAGE}:${BASE_TAG}

ARG IMAGE_NAME
ARG IMAGE_VARIANT

LABEL containers.bootc="1" \
      org.opencontainers.image.title="${IMAGE_NAME}" \
      org.opencontainers.image.description="Bazzite DX with the COSMIC desktop environment replacing KDE Plasma" \
      org.opencontainers.image.licenses="Apache-2.0"

COPY system_files/ /

RUN --mount=type=bind,source=build_files,target=/ctx/build_files,ro \
    IMAGE_NAME="${IMAGE_NAME}" \
    IMAGE_VARIANT="${IMAGE_VARIANT}" \
    /ctx/build_files/build.sh
