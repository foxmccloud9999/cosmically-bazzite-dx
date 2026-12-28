ARG BASE_IMAGE=ghcr.io/ublue-os/bazzite-dx
ARG BASE_TAG=stable
ARG IMAGE_NAME=cosmically-bazzite-dx
ARG IMAGE_VARIANT=desktop
ARG IMAGE_VENDOR=foxmccloud9999

FROM ${BASE_IMAGE}:${BASE_TAG}

ARG BASE_TAG
ARG IMAGE_NAME
ARG IMAGE_VARIANT
ARG IMAGE_VENDOR

LABEL containers.bootc="1" \
      org.opencontainers.image.title="${IMAGE_NAME}" \
      org.opencontainers.image.description="Bazzite DX with the COSMIC desktop environment replacing KDE Plasma" \
      org.opencontainers.image.licenses="Apache-2.0"

COPY system_files/ /

RUN --mount=type=bind,source=build_files,target=/ctx/build_files,ro \
    BASE_TAG="${BASE_TAG}" \
    IMAGE_NAME="${IMAGE_NAME}" \
    IMAGE_VARIANT="${IMAGE_VARIANT}" \
    IMAGE_VENDOR="${IMAGE_VENDOR}" \
    /ctx/build_files/build.sh
