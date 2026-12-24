#!/usr/bin/env bash

#
# Copyright (C) 2022-2026 Kneba <abenkenary3@gmail.com>
#
# Same build flow as build.sh, but the compiler is Snapdragon clang 8.0.6
# from https://github.com/RyuujiX/android-kernel-tools (branch tools).
#

# Function to show an informational message
msg() {
	echo
    echo -e "\e[1;32m$*\e[0m"
    echo
}

err() {
    echo -e "\e[1;41m$*\e[0m"
}

cdir() {
	cd "$1" 2>/dev/null || \
		err "The directory $1 doesn't exists !"
}

# Main
MainPath="$(pwd)"
MainClangPath="${MainPath}/clang"
ClangPath=${MainClangPath}
GCCaPath="${MainPath}/GCC64"
GCCbPath="${MainPath}/GCC32"

# Identity
KERNELNAME=TOM
KERNEL_DEFCONFIG=vendor/asus/X00TD_defconfig
VARIANT=HMP
VERSION=CLO

# Clone Kernel Source
git clone --depth=1 https://$AWAL:$AKHIR@github.com/strongreasons/android_kernel_asus_sdm660 -b r44 --single-branch $DEVICE_CODENAME
#git clone --depth=1 https://$AWAL:$AKHIR@github.com/strongreasons/android_kernel_asus_sdm660 -b 10-apatch --single-branch $DEVICE_CODENAME
#git clone --depth=1 https://$AWAL:$AKHIR@github.com/strongreasons/android_kernel_asus_sdm660 -b sepuluh --single-branch $DEVICE_CODENAME
#git clone --depth=1 https://$AWAL:$AKHIR@github.com/Tiktodz/android_kernel_asus_sdm636 -b tzy --single-branch $DEVICE_CODENAME
#git clone --depth=1 https://$AWAL:$AKHIR@github.com/Tiktodz/android_kernel_asus_sdm636 -b clotzy --single-branch $DEVICE_CODENAME

# Show manufacturer info
MANUFACTURERINFO="ASUSTek Computer Inc."

# Set a commit head
COMMIT_HEAD=$(git log --pretty=format:'%s' -n1)

# Clone Snapdragon Clang 8.0.6
# Source: https://github.com/RyuujiX/android-kernel-tools branch tools
# Path inside that repo: sdclang/linux-x86_64
ClangPath=${MainClangPath}
[[ "$(pwd)" != "${MainPath}" ]] && cd "${MainPath}"
if [ ! -x "$ClangPath/bin/clang" ]; then
	msg "|| Cloning Snapdragon clang 8.0.6 ||"
	rm -rf "${MainPath}/.sdclang-tools"
	git clone --depth=1 --branch tools --filter=blob:none --sparse \
		https://github.com/RyuujiX/android-kernel-tools "${MainPath}/.sdclang-tools"
	git -C "${MainPath}/.sdclang-tools" sparse-checkout set sdclang/linux-x86_64
	rm -rf "$ClangPath"
	mkdir -p "$(dirname "$ClangPath")"
	mv "${MainPath}/.sdclang-tools/sdclang/linux-x86_64" "$ClangPath"
	rm -rf "${MainPath}/.sdclang-tools"
fi
if [ ! -x "$ClangPath/bin/clang" ]; then
	err "Snapdragon clang 8.0.6 was not found in $ClangPath/bin"
	exit 1
fi

# Snapdragon clang 8 links against libtinfo.so.5, which newer distros dropped.
setup_libtinfo5() {
	if ldconfig -p 2>/dev/null | grep -q 'libtinfo\.so\.5' \
		|| [ -e /usr/lib/libtinfo.so.5 ] \
		|| [ -e /lib/x86_64-linux-gnu/libtinfo.so.5 ] \
		|| [ -e /usr/lib/x86_64-linux-gnu/libtinfo.so.5 ]; then
		return
	fi
	if [ -e /usr/lib/libtinfo.so.6 ]; then
		local shim="${MainPath}/.libtinfo5"
		mkdir -p "$shim"
		ln -sf /usr/lib/libtinfo.so.6 "$shim/libtinfo.so.5"
		export LD_LIBRARY_PATH="$shim${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
		return
	fi
	local deb_dir="${MainPath}/.libtinfo5"
	mkdir -p "$deb_dir"
	if [ ! -e "$deb_dir/extracted/lib/x86_64-linux-gnu/libtinfo.so.5" ]; then
		curl -fsSL -o "$deb_dir/libtinfo5.deb" \
			https://deb.debian.org/debian/pool/main/n/ncurses/libtinfo5_6.4-4_amd64.deb \
		|| curl -fsSL -o "$deb_dir/libtinfo5.deb" \
			http://archive.ubuntu.com/ubuntu/pool/universe/n/ncurses/libtinfo5_6.3-2_amd64.deb \
		|| { err "Could not download libtinfo5"; exit 1; }
		dpkg-deb -x "$deb_dir/libtinfo5.deb" "$deb_dir/extracted"
	fi
	export LD_LIBRARY_PATH="$deb_dir/extracted/lib/x86_64-linux-gnu${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
}
setup_libtinfo5

# Clone GCC
mkdir -p $GCCaPath
mkdir -p $GCCbPath
git clone --depth=1 https://github.com/KudProject/aarch64-linux-android-4.9 $GCCaPath
git clone --depth=1 https://github.com/KudProject/arm-linux-androideabi-4.9 $GCCbPath

# Prepare
KERNEL_ROOTDIR=$(pwd)/$DEVICE_CODENAME # IMPORTANT ! Fill with your kernel source root directory.
export LD=ld.lld
export KBUILD_BUILD_USER=eunjix # Change with your own name or else.
export KBUILD_BUILD_HOST=$(cat /etc/hostname) # Change with your own name or else.
IMAGE=$(pwd)/$DEVICE_CODENAME/out/arch/arm64/boot/Image.gz-dtb
CLANG_VER="$("$ClangPath"/bin/clang --version | head -n 1 | perl -pe 's/\(http.*?\)//gs' | sed -e 's/  */ /g' -e 's/[[:space:]]*$//')"
LLD_VER="$("$ClangPath"/bin/ld.lld --version | head -n 1)"
export KBUILD_COMPILER_STRING="$CLANG_VER"
DATE=$(date +"%d%m%Y")
DATE2=$(date +"%d%m%Y"-%H%M)
START=$(date +"%s")

# Java
command -v java > /dev/null 2>&1

# Check Kernel Version
KERVER=$(cd $KERNEL_ROOTDIR; make kernelversion)

# Telegram
export BOT_MSG_URL="https://api.telegram.org/bot$TG_TOKEN/sendMessage"

# Telegram messaging
tg_post_msg() {
  curl -s -X POST "$BOT_MSG_URL" -d chat_id="$TG_CHAT_ID" \
    -d "disable_web_page_preview=true" \
    -d "parse_mode=html" \
    -d text="$1"
}

# Compile time
compile(){
cd ${KERNEL_ROOTDIR}
#curl -LSs "https://raw.githubusercontent.com/Sorayukii/KernelSU-Next/stable/kernel/setup.sh" | bash -s hookless
# Additional command (if you're lazy to commit :v)
sed -i 's/CONFIG_LOCALVERSION=.*/CONFIG_LOCALVERSION="-TheOneMemory"/g' arch/arm64/configs/$KERNEL_DEFCONFIG
export HASH_HEAD=$(git rev-parse --short HEAD)
export COMMIT_HEAD=$(git log --oneline -1)
make -j$(nproc) O=out ARCH=arm64 $KERNEL_DEFCONFIG

# Menyimpan log kompilasi ke dalam file build_log.txt menggunakan fungsi tee
make -j$(nproc) ARCH=arm64 O=out \
    LD_LIBRARY_PATH="${ClangPath}/lib:${LD_LIBRARY_PATH}" \
    PATH=$ClangPath/bin:$GCCaPath/bin:$GCCbPath/bin:/usr/bin:${PATH} \
    CC=${ClangPath}/bin/clang \
    NM=${ClangPath}/bin/llvm-nm \
    CXX=${ClangPath}/bin/clang++ \
    AR=${ClangPath}/bin/llvm-ar \
    STRIP=${ClangPath}/bin/llvm-strip \
    OBJCOPY=${ClangPath}/bin/llvm-objcopy \
    OBJDUMP=${ClangPath}/bin/llvm-objdump \
    OBJSIZE=${ClangPath}/bin/llvm-size \
    READELF=${ClangPath}/bin/llvm-readelf \
    CROSS_COMPILE=aarch64-linux-android- \
    CROSS_COMPILE_ARM32=arm-linux-androideabi- \
    CLANG_TRIPLE=aarch64-linux-gnu- \
    HOSTAR=${ClangPath}/bin/llvm-ar \
    HOSTCC=${ClangPath}/bin/clang \
    HOSTCXX=${ClangPath}/bin/clang++ 2>&1 | tee build_log.txt

   # Cek apakah image kernel berhasil dibuat
   if ! [ -a "$IMAGE" ]; then
	finerr "build_log.txt"
	exit 1
   fi
   git clone $ANYKERNEL -b polos AnyKernel
   cp $IMAGE AnyKernel
}

# Push kernel to telegram
function push() {
    cd AnyKernel
    curl -F document="@$ZIP_FINAL.zip" "https://api.telegram.org/bot$TG_TOKEN/sendDocument" \
        -F chat_id="$TG_CHAT_ID" \
        -F "disable_web_page_preview=true" \
        -F "parse_mode=html" \
        -F caption="✅<b>Build Done</b>
        - <code>$((DIFF / 60)) minute(s) $((DIFF % 60)) second(s)... </code>

        <b>📅 Build Date: </b>
        -<code>$DATE</code>

        <b>🐧 Linux Version: </b>
        -<code>$KERVER</code>

         <b>💿 Compiler: </b>
        -<code>$CLANG_VER</code>

        <b>📱 Device: </b>
        -<code>$DEVICE_CODENAME x ($MANUFACTURERINFO)</code>

        <b>🆑 Changelog: </b>
        - <code>$COMMIT_HEAD</code>
        <b></b>

        <b>Ⓜ MD5: </b>
        - <code>$MD5CHECK</code>
        <b></b>
        #O #Q #$VERSION #$VARIANT"
}

# Find Error
function finerr() {
    local LOG_FILE=$1
    # Mengirimkan file log error sebagai dokumen ke Telegram
    curl -s -F document="@$LOG_FILE" "https://api.telegram.org/bot$TG_TOKEN/sendDocument" \
        -F chat_id="$TG_CHAT_ID" \
        -F "disable_web_page_preview=true" \
        -F "parse_mode=html" \
        -F caption="❌ <b>Kompilasi Gagal!</b>

<i>Silakan cek file <b>build_log.txt</b> yang dilampirkan untuk melihat detail error-nya.</i>"
    exit 1
}

# Zipping
function zipping() {
    cd AnyKernel || exit 1
    zip -r9 $KERNELNAME-$VARIANT-$VERSION-$KERVER-"$DATE" * -x .git README.md ./*placeholder anykernel-real.sh .gitignore  zipsigner* *.zip

    ZIP_FINAL="$KERNELNAME-$VARIANT-$VERSION-$KERVER-$DATE"

    msg "|| Signing Zip ||"
    tg_post_msg "<code>🔑 Signing Zip file with AOSP keys..</code>"

    mv $ZIP_FINAL* kernel.zip
    curl -sLo zipsigner-3.0-dexed.jar https://github.com/Magisk-Modules-Repo/zipsigner/raw/master/bin/zipsigner-3.0-dexed.jar
    java -jar zipsigner-3.0-dexed.jar kernel.zip kernel-signed.zip
    ZIP_FINAL="$ZIP_FINAL-signed"
    mv kernel-signed.zip $ZIP_FINAL.zip
    MD5CHECK=$(md5sum "$ZIP_FINAL.zip" | cut -d' ' -f1)
    cd ..
}

compile
zipping
END=$(date +"%s")
DIFF=$(($END - $START))
push
