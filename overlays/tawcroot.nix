{
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "tawcroot";
  version = "8-unstable-2026-12-02";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "wmww";
    repo = "tawc";
    rev = "428977807a86f22eb2c662646603e468c17535c2";
    hash = "sha256-aNshN6txHMwm44ZMA2PN12yfW8/iLdXYsbW+XCdpS+M=";
  };

  sourceRoot = "${finalAttrs.src.name}/tawcroot";

  buildFlags = [ "tawcroot" ];

  enableParallelBuilding = true;

  makeFlags = [
    "ABI=host"
    "OUT=build/tawcroot-host"
    "READELF=${stdenv.cc.targetPrefix}readelf"
    "UBSAN="
  ];

  env = {
    NIX_CFLAGS_COMPILE = "-fno-pie";
    NIX_CFLAGS_LINK = "-no-pie";
  };

  installPhase = ''
    runHook preInstall

    install -D --mode=0755 build/tawcroot-host/${finalAttrs.meta.mainProgram} $out/bin/${finalAttrs.meta.mainProgram}
    ${stdenv.cc.targetPrefix}strip --strip-unneeded $out/bin/${finalAttrs.meta.mainProgram}

    runHook postInstall
  '';

  meta = {
    mainProgram = "tawcroot";
    platforms = [ "x86_64-linux" ];
  };
})
