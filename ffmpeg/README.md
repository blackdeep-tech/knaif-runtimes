# The media pack: knaif's own ffmpeg

A reduced, static build of `ffmpeg` and `ffprobe` that knaif runs as a separate program, found
before any ffmpeg on `PATH`. It exists so that media skills work on a PC where the user installed
nothing, including Windows with Smart App Control on, where an unsigned ffmpeg is blocked.

Two packs are built from the same recipe: the **media pack**, which knaif installs by default,
and the **HEVC pack**, the same build plus x265, installed only when a person asks for it. Installed,
the HEVC pack takes the media pack's place, so one ffmpeg is on disk and in use.

## What it contains

- **Writes only what the recipes use.** The libraries are the ones in `allowlist.txt`: x264,
  LAME, Opus, libvpx, SVT-AV1, Ogg/Vorbis, Theora, WebP, and dav1d for AV1 input; x265 in the HEVC
  pack alone. A line of the allowlist may name the targets and pack kinds it is kept for
  (`stages.sh`): `x265 hevc`, `amf win64`.
- **H.265 from the machine first.** The media pack carries no x265. On Windows it is built with
  the graphics drivers' H.265 encoders (NVIDIA NVENC, AMD AMF, Intel QSV), from their MIT-licensed
  headers and loaders (nv-codec-headers, AMF, libvpl); each runs only where its driver is
  installed, and knaif uses the first that works. Where none does, knaif offers the HEVC pack.
  knaif's `contracts/runtimes/media.capabilities.yaml` lists the encoders, filters and output formats the
  media engine can name; a test fails when the engine names something that list lacks, and checks
  a built pack against it (knaif's `toolkits/media` tests, with `KNAIF_MEDIA_PACK_BIN=<pack>/bin`).
- **Reads any common file.** Decoders and demuxers stay ffmpeg's native set.
- **Local files only.** No network protocols (only `file` and `pipe`), no capture devices, no
  hardware decoding. Every result but H.265 is the same on every machine; H.265 depends on the
  encoder that wrote it.
- **Licence:** the build enables GPL components (x264; x265 in the HEVC pack), so each pack is
  distributed under the GPL, version 2 or later (`LICENSE.txt`), with its source. knaif runs it as
  a separate program and is not a combined work with it. The HEVC pack's notices say that patent
  licences H.265 may need are the user's responsibility, as x265 and FFmpeg say.
- **Third-party notices:** the libraries inside keep their own licences (LGPL, BSD, MIT, ISC,
  zlib, and the AOM patent licence), and most ask that a binary carry their notices. Every pack
  carries `NOTICES.txt`: an index of its components and their licences, then each licence text in
  full, read from the very sources that were compiled.

## Building

```bash
bash ffmpeg/build.sh <line> <out-dir> [target] [kind]   # line: 9.0 | 8.1 | 7.1; target: win64 | linux64
                                                        # kind: media (default) | hevc
```

Linux with docker; on Windows, inside WSL with Docker Desktop's WSL integration on. The build
tooling is BtbN's FFmpeg-Builds at the commit in `PINS`: it cross-builds every library from the
source commit its stage script pins, in docker. `build.sh` switches off every stage not on the
allowlist, adds the variant in `variants/`, and builds ffmpeg at the release tag `PINS` names for
the line. The pack lands in `<out-dir>` with `BUILD.txt` (every pinned version), the licence and
`NOTICES.txt`.
The tooling's checkout and download cache live in `$KNAIF_RUNTIMES_WORK` (default
`~/.cache/knaif-runtimes`), never in the repository.

### macOS

```bash
bash ffmpeg/build-macos.sh --pins [kind]                # anywhere: what would be built, from which commits
bash ffmpeg/build-macos.sh <line> <out-dir> [kind]      # on the Mac (the Mac's own architecture)
```

BtbN's tooling has no macOS target, so `build-macos.sh` builds the same libraries natively with
the Mac's clang. It reads each library's repository and commit from the same BtbN stage scripts,
at the same BtbN commit, so the three platforms compile the same sources. It uses the same ffmpeg
configuration and needs no docker. libiconv is the one difference: macOS ships it as a system
library, and ffmpeg uses that copy. The build tools come from Homebrew (the list is in the
script's header) and only run at build time. The script refuses a binary that links anything but
the system's own libraries. The minimum macOS is 12 (`MACOSX_DEPLOYMENT_TARGET`). It writes the
source set beside the pack (`<out-dir>-sources/`), since the Mac has no download cache for
`sources.sh` to read. If x265's or libvpx's assembly does not build on a given Mac,
`X265_CMAKE_EXTRA=-DENABLE_ASSEMBLY=OFF` and `LIBVPX_TARGET=<target>` are the escape hatches.
The macOS media pack does not build VideoToolbox's H.265 encoder yet; that waits for a check on a
Mac. Until then, H.265 on a Mac takes the HEVC pack.

## Notices

`notices.txt` names, for every stage in `allowlist.txt` and for ffmpeg itself, its licence and the
licence files in its source tree (`-` for a stage nothing of which is in the pack, such as build
tools). A file written `<path>:<first>-<last>` stands for those lines only: nv-codec-headers has no
licence file, and each header carries its MIT notice in its opening comment.
`notices.sh` writes `NOTICES.txt` from it; `build.sh` runs it last through
`pack-notices.sh`, which reads the libraries' files from the build tooling's download cache, and
`build-macos.sh` from its own source trees. The build stops, and writes no notices, when a stage
the allowlist keeps has no line in `notices.txt`, or a file a line names is not in the source: a
library added to the allowlist needs its line first.

```bash
bash ffmpeg/tests/notices_test.sh                          # no build, docker or network
bash ffmpeg/pack-notices.sh <line> <pack-dir> [target] [kind]   # re-write a pack's notices (after build.sh)
```

## Sources

```bash
bash ffmpeg/sources.sh <line> <out-dir> [target] [kind]   # after build.sh, on the same machine
```

The pack is GPL, so each published pack goes out with its complete corresponding source:
`ffmpeg-<version>.tar.xz` (ffmpeg at the pinned tag), `libraries/<stage>.tar.xz` (every linked
library's source, copied from the build tooling's download cache, so they are the bytes that were
compiled), `FFmpeg-Builds-<commit>.tar.xz` (the tooling) and `knaif-runtimes-ffmpeg.tar.xz` (this
folder). `SOURCES.txt` lists each file's sha256 and origin. The script recomputes each library
archive's name from the download command its stage pins, and stops when one is missing.
