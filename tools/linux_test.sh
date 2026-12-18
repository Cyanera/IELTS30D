#!/bin/bash
# تشغيل اختبارات Core على لينكس داخل حاوية Swift مفكوكة (للتحقق فقط).
SW=${SWIFT_CHROOT:-/tmp/swiftimg/root}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
rm -rf $SW/work && mkdir -p $SW/work && cp -r "$ROOT/App" "$ROOT/Tests" "$ROOT/Package.swift" $SW/work/ && mkdir -p $SW/work/tools && cp -r "$ROOT/tools/vocab_src" $SW/work/tools/
mountpoint -q $SW/proc || mount -t proc proc $SW/proc
mountpoint -q $SW/dev || mount --bind /dev $SW/dev
chroot $SW /usr/bin/env SWIFT_BACKTRACE=enable=no HOME=/tmp LD_LIBRARY_PATH=/usr/lib/swift/linux:/usr/lib/x86_64-linux-gnu \
  /bin/bash -c "cd /work && swift test 2>&1" | tail -${TAIL:-60}
