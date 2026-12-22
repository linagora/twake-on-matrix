# Twake Chat AppImage

Twake Chat can be packaged as an AppImage.

## Building

- Ensure you install `appimagetool`

```shell
flutter build linux

# copy binaries to appimage dir
cp -r build/linux/{x64,arm64}/release/bundle appimage/TwakeChat.AppDir
cd appimage

# prepare AppImage files
cp FluffyChat.desktop TwakeChat.AppDir/
mkdir -p TwakeChat.AppDir/usr/share/icons
cp ../assets/logo.svg TwakeChat.AppDir/fluffychat.svg
cp AppRun TwakeChat.AppDir

# build the AppImage
appimagetool TwakeChat.AppDir
```
