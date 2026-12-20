# LinuxiumOS — common tasks
#
#   make validate    run all repository checks (same as CI)
#   make preview     render the boot screen mock to docs/boot-preview.png
#   make assets      regenerate theme images from the mascot artwork
#   make iso         build the Linuxium live ISO (needs live-build)
#   make install-*   apply branding to the *running* system (sudo)

.PHONY: all validate preview assets iso sync-deps \
        install-theme install-grub install-branding install-all

all: validate

validate:
	./scripts/validate.sh

preview:
	./scripts/render-boot-preview.sh docs/boot-preview.png

assets:
	./scripts/generate-theme-assets.sh

sync-deps:
	./scripts/setup-build-deps.sh

iso:
	./scripts/build-iso.sh

install-theme:
	sudo ./scripts/install-plymouth-theme.sh

install-grub:
	sudo ./scripts/install-grub-theme.sh

install-branding:
	sudo ./scripts/install-branding.sh

install-all: install-theme install-grub install-branding
