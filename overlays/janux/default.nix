{
  lib,
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "janux";
  version = "0.5.9";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "Era-Nova";
    repo = "oronix";
    tag = "v${finalAttrs.version}";
    hash = "sha256-c+BfzbVaLZGynS5T7iM7iU6g2uqvoWb0Pbi6Yip7WcI=";
  };

  sourceRoot = "${finalAttrs.src.name}/janux";

  patches = [ ./rootfs-opath.patch ];

  postPatch = ''
    substituteInPlace Makefile --replace-fail "readelf " "${stdenv.cc.targetPrefix}readelf "
  '';

  buildFlags = [ "janux" ];

  makeFlags = [
    "HOST_ARCH=${stdenv.hostPlatform.parsed.cpu.name}"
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
