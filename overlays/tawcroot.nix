{
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "tawcroot";
  version = "8-unstable-2026-12-19";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "wmww";
    repo = "tawc";
    rev = "dbbb0028b95c229b61c32f65f5d3138e68b210e1";
    hash = "sha256-OXmEm4PGj/rvzCo3f4DYyq12kG82qPxbxEF8GnzzSJw=";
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
