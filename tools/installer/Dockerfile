# The programs that make Windows files, pinned: a dated Debian image and the
# Debian archive of that same day, so every machine gets the same versions.
#
#   nsis    makes the setup program (tools/maak_installer.slarp)
#   mingw   builds the music engine and Jolt for Windows
#           (tools/bouw_barelymusician.slarp windows, tools/bouw_jolt.slarp windows)
#   linux   builds Jolt for Linux on both processors (tools/bouw_jolt.slarp)
#   schijf  takes SDL out of a disk image of macOS (tools/haal_bibliotheken.slarp)
#   arch    makes the Arch Linux package (tools/maak_installer.slarp); nothing is
#           added to that image, so its pin is all it needs
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979 AS basis
RUN sed -i \
		-e 's|^URIs: http://deb.debian.org/debian-security$|URIs: http://snapshot.debian.org/archive/debian-security/20261218T000000Z|' \
		-e 's|^URIs: http://deb.debian.org/debian$|URIs: http://snapshot.debian.org/archive/debian/20261218T000000Z|' \
		/etc/apt/sources.list.d/debian.sources \
	&& echo 'Acquire::Check-Valid-Until "false"; Acquire::Retries "5";' >/etc/apt/apt.conf.d/99snapshot

FROM basis AS nsis
RUN apt-get update && apt-get install -y --no-install-recommends nsis && rm -rf /var/lib/apt/lists/*

FROM basis AS mingw
RUN apt-get update && apt-get install -y --no-install-recommends \
		ca-certificates cmake git g++-mingw-w64-x86-64-posix ninja-build python3 \
	&& rm -rf /var/lib/apt/lists/*

FROM basis AS linux
RUN apt-get update && apt-get install -y --no-install-recommends \
		binutils ca-certificates cmake git g++-x86-64-linux-gnu g++-aarch64-linux-gnu ninja-build python3 \
	&& rm -rf /var/lib/apt/lists/*

FROM basis AS schijf
RUN apt-get update && apt-get install -y --no-install-recommends 7zip && rm -rf /var/lib/apt/lists/*

FROM --platform=linux/amd64 archlinux:base-devel@sha256:754e5935939a70ad97ee24578ecab61bd0d04575d9d6ad0a4063bda57c825d36 AS arch
