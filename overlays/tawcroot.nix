{
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "tawcroot";
  version = "8-unstable-2026-12-08";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "wmww";
    repo = "tawc";
    rev = "30462e6943727d2d11e4a73044ead165ce9876a0";
    hash = "sha256-IY7f3Vc7ndv1NRVaeZWOhdPj3e2Mzp2SzrpEYGkm5JM=";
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
