{
  lib,
  stdenv,
  fetchFromGitHub,
  glibc,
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

  # A symlink inside a bind (a nix out-link in the bound home
  # pointing at /nix/store/...) was chased by the kernel on the
  # host, where the absolute target does not exist. Walk bind
  # components and splice links through the guest view instead.
  patches = [ ./tawcroot-bind-symlink.patch ];

  patchFlags = [ "-p2" ];

  buildFlags = [ "tawcroot" ];

  # ABI=aarch64 expects NDK clang with bionic headers; with the
  # nixpkgs clang the libc/kernel headers must be explicit.
  buildInputs = lib.optionals stdenv.hostPlatform.isAarch64 [glibc.dev];

  # With glibc headers, <linux/stat.h> hides S_IS*/S_IX* and the
  # freestanding build never includes <sys/stat.h> to get them back.
  postPatch = lib.optionalString stdenv.hostPlatform.isAarch64 ''
    substituteInPlace include/tawc_uapi.h \
      --replace-fail '#if __STDC_HOSTED__' '#if 1'
  '';

  enableParallelBuilding = true;

  makeFlags = [
    "ABI=${if stdenv.hostPlatform.isAarch64 then "aarch64" else "host"}"
    "OUT=build/tawcroot"
    "READELF=${stdenv.cc.targetPrefix}readelf"
    "UBSAN="
  ]
  ++ lib.optionals stdenv.hostPlatform.isAarch64 [
    "CC=${stdenv.cc.targetPrefix}clang"
    "STRIP=${stdenv.cc.targetPrefix}strip"
  ];

  env = {
    NIX_CFLAGS_COMPILE = "-fno-pie";
    # The Android ABI link passes --image-base, which GNU ld rejects;
    # lld (the pkgsLLVM stdenv's linker) accepts it.
    NIX_CFLAGS_LINK = "-no-pie" + lib.optionalString stdenv.hostPlatform.isAarch64 " -fuse-ld=lld";
  };

  installPhase = ''
    runHook preInstall

    install -D --mode=0755 build/tawcroot/${
      if stdenv.hostPlatform.isAarch64 then "libtawcroot.so" else "tawcroot"
    } $out/bin/${finalAttrs.meta.mainProgram}
    ${stdenv.cc.targetPrefix}strip --strip-unneeded $out/bin/${finalAttrs.meta.mainProgram}

    runHook postInstall
  '';

  meta = {
    mainProgram = "tawcroot";
    platforms = [
      "x86_64-linux"
      "aarch64-linux"
    ];
  };
})
