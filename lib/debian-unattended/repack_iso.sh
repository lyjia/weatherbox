#!/bin/bash
set -euo pipefail

# === Configuration ===
ORIG_ISO="${1:?Usage: $0 <path-to-debian.iso>}"
PRESEED="${2:-preseed.cfg}"
OUTPUT_ISO="debian-trixie-preseeded.iso"
WORKDIR="$(mktemp -d)"

if [ ! -f "$PRESEED" ]; then
    echo "Error: preseed file '$PRESEED' not found."
    exit 1
fi

echo "=== Extracting ISO to $WORKDIR/iso ==="
mkdir -p "$WORKDIR/iso"
# Use xorriso to extract (preserves boot records)
xorriso -osirrox on -indev "$ORIG_ISO" -extract / "$WORKDIR/iso"

# Make everything writable so we can modify it
chmod -R u+w "$WORKDIR/iso"

echo "=== Injecting preseed.cfg ==="
cp "$PRESEED" "$WORKDIR/iso/preseed.cfg"

echo "=== Modifying ISOLINUX boot config (BIOS) ==="
# Modify the default boot entry to pass preseed parameters.
# Targets isolinux configs — there may be multiple.
for cfg in "$WORKDIR/iso/isolinux/isolinux.cfg" \
           "$WORKDIR/iso/isolinux/gtk.cfg" \
           "$WORKDIR/iso/isolinux/txt.cfg" \
           "$WORKDIR/iso/isolinux/adtxt.cfg"; do
    if [ -f "$cfg" ]; then
        # Add auto and preseed to any 'append' lines for the install entries
        sed -i '/^[[:space:]]*append .*initrd=/ {
            /preseed/! s|$| auto=true priority=critical preseed/file=/cdrom/preseed.cfg|
        }' "$cfg"
        echo "  Modified: $cfg"
    fi
done

# Set timeout to 1 (10ths of a second) so it auto-selects immediately
if [ -f "$WORKDIR/iso/isolinux/isolinux.cfg" ]; then
    sed -i 's/^timeout .*/timeout 1/' "$WORKDIR/iso/isolinux/isolinux.cfg"
fi

echo "=== Modifying GRUB boot config (UEFI) ==="
GRUB_CFG="$WORKDIR/iso/boot/grub/grub.cfg"
if [ -f "$GRUB_CFG" ]; then
    sed -i '/linux .*\/vmlinuz/ {
        /preseed/! s|$| auto=true priority=critical preseed/file=/cdrom/preseed.cfg|
    }' "$GRUB_CFG"
    # Set timeout to 1 second
    sed -i 's/^set timeout=.*/set timeout=1/' "$GRUB_CFG"
    echo "  Modified: $GRUB_CFG"
fi

echo "=== Extracting MBR and EFI boot images for ISO rebuild ==="
# Extract the MBR template from the original ISO
dd if="$ORIG_ISO" bs=1 count=432 of="$WORKDIR/isohdpfx.bin" 2>/dev/null

echo "=== Rebuilding ISO ==="
# Rebuild with both BIOS (isolinux) and UEFI (El Torito) boot support
xorriso -as mkisofs \
    -r -V "DEBIAN_PRESEED" \
    -o "$OUTPUT_ISO" \
    -J -joliet-long \
    -isohybrid-mbr "$WORKDIR/isohdpfx.bin" \
    -partition_offset 16 \
    -b isolinux/isolinux.bin \
    -c isolinux/boot.cat \
    -no-emul-boot \
    -boot-load-size 4 \
    -boot-info-table \
    -eltorito-alt-boot \
    -e boot/grub/efi.img \
    -no-emul-boot \
    -isohybrid-gpt-basdat \
    "$WORKDIR/iso"

echo "=== Cleanup ==="
rm -rf "$WORKDIR"

echo ""
echo "Done. Output: $OUTPUT_ISO"
echo "Write to SD card with:"
echo "  sudo dd if=$OUTPUT_ISO of=/dev/sdX bs=4M status=progress conv=fsync"
echo "(Replace /dev/sdX with your actual SD card device.)"