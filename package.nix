{
  lib,
  callPackage,
  swiftPackages,
  swift,
  swiftpm,
}:

let
  # nixpkgs-unstable still has SDK 27.0; use apple-sdk_27 once it has https://github.com/NixOS/nixpkgs/pull/608523.
  staging = builtins.fetchTarball {
    url = "https://github.com/NixOS/nixpkgs/archive/f930bb533c68dbd9c4b31b4d783362d0eac02317.tar.gz";
    sha256 = "sha256-PfrPlDSOyKBLF34aMg0TH3tSPNhOAkdk55ROmW2bJXY=";
  };
  sdk = (callPackage "${staging}/pkgs/by-name/ap/apple-sdk/package.nix" {
    darwinSdkMajorVersion = "27";
  }).overrideAttrs (old: {
    # nixpkgs takes SQLite out of the SDK but leaves the module map that needs it.
    postFixup = (old.postFixup or "") + ''
      sdk=$out/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk
      cp ${old.src}/usr/include/sqlite3*.h $sdk/usr/include/
      cp -P ${old.src}/usr/lib/libsqlite3*.tbd $sdk/usr/lib/
    '';
  });
in
swiftPackages.stdenv.mkDerivation {
  pname = "clipboard-manager";
  version = "unstable";

  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./Package.swift
      ./Resources
      ./Sources
      ./Tests
      ./scripts
    ];
  };

  nativeBuildInputs = [
    swift
    swiftpm
  ];
  buildInputs = [ sdk ];

  buildPhase = ''
    runHook preBuild
    export HOME=$TMPDIR
    swift build -c release --disable-sandbox --product ClipboardManager \
      -Xlinker -platform_version -Xlinker macos -Xlinker 27.3 -Xlinker 27.3
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    app=$out/Applications/ClipboardManager.app/Contents
    mkdir -p $app/MacOS $out/libexec/clipboard-manager
    cp .build/release/ClipboardManager $app/MacOS/
    cp Resources/Info.plist $app/
    cp scripts/{sign,signing-identity,install,install-from-nix}.sh $out/libexec/clipboard-manager/
    runHook postInstall
  '';

  meta = {
    description = "Clipboard history app opened with Option+V";
    homepage = "https://github.com/senkenn/clipboard-manager";
    license = lib.licenses.mit;
    platforms = [ "aarch64-darwin" ];
  };
}
