#!/bin/sh -ve
echo "Setup Linux dependencies"

if command -v apt 2>&1 >/dev/null
then
        sudo apt update
        sudo apt-get install -y clang cmake ninja-build \
                                pkg-config libgtk-3-dev libsecret-1-dev \
                                libcurl4-openssl-dev libmpv-dev \
                                libwebkit2gtk-4.1-dev default-jdk-headless
fi

flutter config --enable-linux-desktop
flutter clean
flutter pub get && flutter pub run build_runner build --delete-conflicting-outputs
flutter build linux --profile -v
