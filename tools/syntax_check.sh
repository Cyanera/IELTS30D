#!/bin/bash
# فحص صيغة Swift لملفات الواجهة (بدون SwiftUI) داخل حاوية Swift على لينكس.
SW=${SWIFT_CHROOT:-/tmp/swiftimg/root}
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
rm -rf $SW/work && mkdir -p $SW/work && cp -r "$ROOT/App" $SW/work/
mountpoint -q $SW/proc || mount -t proc proc $SW/proc
mountpoint -q $SW/dev || mount --bind /dev $SW/dev
chroot $SW /usr/bin/env SWIFT_BACKTRACE=enable=no HOME=/tmp LD_LIBRARY_PATH=/usr/lib/swift/linux:/usr/lib/x86_64-linux-gnu \
  /bin/bash -c 'cd /work && for f in App/*.swift App/UI/*.swift; do swiftc -parse "$f" 2>&1 | head -20; done; echo parsed'
