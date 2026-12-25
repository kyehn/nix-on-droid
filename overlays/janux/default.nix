{
  lib,
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "janux";
  version = "prerelease-unstable-2026-12-25";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "qrzbing";
    repo = "oronix";
    rev = "1a9938a4d0b95d9aff6768da8771f46e4a1c5449";
    hash = "sha256-AnoNtk/yf/2qnhwuj/NPxy3hUlaPmEAl6tIIbsQgw6Y=";
  };

  sourceRoot = "${finalAttrs.src.name}/janux";

  patches = [
    # session-login passes "/" as the rootfs (the guest view is assembled
    # from binds); an Android app may search "/" but SELinux denies
    # opening it for reading, so canonicalize it with O_PATH as bind
    # hosts already are. Without this janux dies at startup with
    # "cannot open rootfs directory (err=-13)".
    ./janux-rootfs-opath.patch
  ];

  postPatch = ''
    substituteInPlace Makefile --replace-fail "readelf " "${stdenv.cc.targetPrefix}readelf "
  '';

  buildFlags = [ "janux" ];

  makeFlags = [
    "HOST_ARCH=${stdenv.hostPlatform.parsed.cpu.name}"
    # As upstream's Android build: no ORONIX_TEST_* environment hooks.
    "EXTRA_CFLAGS=-DJANUX_ENABLE_TEST_HOOKS=0"
  ];

  installPhase = ''
    runHook preInstall

    install -D --mode=0755 ${finalAttrs.meta.mainProgram} $out/bin/${finalAttrs.meta.mainProgram}
    ${stdenv.cc.targetPrefix}strip --strip-unneeded $out/bin/${finalAttrs.meta.mainProgram}

    runHook postInstall
  '';

  meta = {
    mainProgram = "janux";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
