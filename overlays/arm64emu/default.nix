{
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation (finalAttrs: {
  pname = "arm64emu";
  version = "0-unstable-2026-12-24";

  __structuredAttrs = true;
  strictDeps = true;

  src = fetchFromGitHub {
    owner = "sylirre";
    repo = "arm64emu";
    rev = "86d132d460d409f064a191ea47c4fbcdec00dd72";
    hash = "sha256-5CbR0Plx7WgXPeeEyXy2bU4CpizbiKt/aRFA5tAu7Z4=";
  };

  patches = [
    ./fix-unfollowed-magic-links.patch
    # The emulated execve used to wind the guest's brk heap back to the break it
    # had before any guest program ran, which unmapped the live SIGSYS signal
    # frame the exec returned through (the guest's alternate signal stack is a
    # chunk of that very heap). Upstream now reclaims the heap in the exec
    # sweep; the patch keeps every mapping holding a live frame out of it. The
    # frame is found by asking whether it lies inside the alternate signal
    # stack its ucontext names: SS_ONSTACK says only that the interrupted stack
    # pointer was on that stack, which is false for a trap taken on the
    # thread's ordinary stack.
    ./fix-exec-sweep-signal-frame.patch
    # After a fork the child's libc still lists the parent's threads (musl
    # marks their tid dead but leaves them linked), and that list is walked on
    # the child's next fork. Keep their monitor records so the exec sweep keeps
    # the TLS blocks holding those records instead of unmapping them under the
    # child's feet.
    ./fix-fork-child-thread-records.patch
    # --work-dir and the program are resolved before cng_install_monitor, so
    # the optimistic route's openat2 ran with no SIGSYS handler installed yet.
    # Android 13's app filter refuses openat2, and the trap killed the process
    # before the monitor could start (exit 159). The fix keeps that resolution
    # on the plain-openat fallback until the handler exists; the patch also
    # adds the regression test (an ambient filter that traps openat2, M30).
    ./fix-startup-openat2-before-sigsys.patch
    # Upstream 68fa3edf lists the monitor's own descriptors for a fork child
    # to close, but a pathname AF_UNIX bind/connect takes its pin's
    # descriptor over without taking it off that list. The number is closed
    # and reused by the guest's next close-on-exec pipe, which every fork
    # child then closes as if it were the monitor's: git's child dup2 of
    # the pipe fails EBADF. The patch takes the descriptor off the list at
    # both transfers, clears the list at an exec (whose sweep closes what
    # it listed), and has the fork child close only the very descriptor
    # that was listed -- dev/ino/mode and the O_PATH the pin was opened
    # with, not whatever now has its number. It also stops a CLONE_FILES
    # child closing listed descriptors out of the table it shares with
    # its parent, and lists the descriptors fd_lower and the DAC bypass
    # hold across calls that may block.
    ./fix-ownfd-stale-unixsock.patch
  ];

  buildTarget = "arm64emu";

  env = {
    ARM64EMU_NATIVE_CFLAGS = "-Werror";
    # A non-PIE arm64emu occupies the low addresses that ET_EXEC guests such
    # as login-inner are linked at; a static PIE leaves them free for the
    # native tier instead of falling back to the emulator.
    NIX_CFLAGS_COMPILE = "-fPIE";
    NIX_CFLAGS_LINK = "-static-pie";
  };

  installPhase = ''
    runHook preInstall

    install -D --mode=0755 build/${finalAttrs.meta.mainProgram} $out/bin/${finalAttrs.meta.mainProgram}
    ${stdenv.cc.targetPrefix}strip --strip-unneeded $out/bin/${finalAttrs.meta.mainProgram}

    runHook postInstall
  '';

  meta = {
    mainProgram = "arm64emu";
    platforms = [ "aarch64-linux" ];
  };
})
