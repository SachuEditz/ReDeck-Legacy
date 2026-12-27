# Third-party notices and dependency inventory

The project MIT license is for ReDeck's original materials. Third-party materials remain under their individual licenses. No dependency wheels, source packages, runtime DLLs, SDKs, executables or installer/compiler binaries are shipped in this source archive.

The following is the maintainer's installed review environment for 4.3.2, not a complete binary software bill of materials. The unmodified license reference files in [third_party/](third_party/) were collected from the installed distributions on the maintainer's computer; some documents cover components not used by ReDeck. Metadata labels are descriptive, not substitutes for license terms.

| Distribution | Version | Metadata license | Reference files collected |
|---|---|---|---|
| altgraph | 0.17.5 | MIT | 1 |
| comtypes | 1.5.0 | MIT | 1 |
| nvidia-ml-py | 13.620.70 | BSD | 0 |
| packaging | 26.4 | Apache-2.0 OR BSD-2-Clause | 3 |
| pefile | 2024.8.26 | MIT | 1 |
| pillow | 13.0.0 | MIT-CMU | 1 |
| pip | 26.2.2 | MIT | 22 |
| psutil | 7.2.2 | BSD-3-Clause | 1 |
| pycaw | 20260927 | MIT | 1 |
| pyinstaller | 6.22.3 | GPLv2-or-later with a special exception which allows to use PyInstaller to build and distribute non-free programs (including commercial ones) | 1 |
| pyinstaller-hooks-contrib | 2026.11 | Unspecified | 1 |
| pywin32 | 312 | PSF | 8 |
| pywin32-ctypes | 0.2.3 | BSD-3-Clause | 1 |
| pywinauto | 0.6.9 | BSD 3-clause | 1 |
| setuptools | 84.2.1 | MIT | 15 |
| six | 1.17.0 | MIT | 1 |
| typing_extensions | 4.16.0 | PSF-2.0 | 1 |
| websocket-client | 1.9.2 | Apache-2.0 | 1 |
| winrt-runtime | 4.2.1 | MIT | 1 |
| winrt-Windows.Foundation | 4!10.0.28000.3231 | MIT | 1 |
| winrt-Windows.Foundation.Collections | 4!10.0.28000.3231 | MIT | 1 |
| winrt-Windows.Media | 4!10.0.28000.3231 | MIT | 1 |
| winrt-Windows.Media.Control | 4!10.0.28000.2957 | MIT | 1 |
| winrt-Windows.Storage.Streams | 4!10.0.28000.3231 | MIT | 1 |

NVIDIA's nvidia-ml-py 13.620.70 did not have a separately collected dist-info license file. Its exact version's published BSD terms and copyright notice are available at https://pypi.org/project/nvidia-ml-py/13.620.70/ . Obtain and preserve the exact text in any binary distribution. The Python and Tk reference files collected locally are in third_party/runtime; they do not cover every runtime library.

## OBS and the packaging tools

ReDeck 4.3.2 independently implements the OBS WebSocket v5 JSON protocol, consuming websocket-client (Apache-2.0). The previous obsws-python dependency is excluded from the current build. Earlier historical builds/tags may still reference the previous dependency, and are not approved binary distributions. Protocol reference: https://github.com/obsproject/obs-websocket/blob/master/docs/generated/protocol.md .

PyInstaller provides a distribution exception for applications built using it; dependency terms still apply (https://pyinstaller.org/en/stable/license.html). Community hooks have separate standard-hook and runtime-hook terms (see the collected file). The installer compiler is obtained separately; review the exact version's terms (https://jrsoftware.org/inno-setup). pywin32 includes multiple licenses; the adodbapi component was not found in the supplied EXE or bundle inventory.

## Binary-release gate

The supplied build inventories show Python, Tcl/Tk, Pillow native extensions, OpenSSL, libffi, libtommath, zlib, Microsoft runtime files and other native components. They do not provide complete provenance, versions or distribution rights. Before publishing binaries, record the exact dependencies and corresponding notices (including native libraries and embedded code); confirm Microsoft redistribution permissions (https://learn.microsoft.com/en-us/cpp/windows/redistributing-visual-cpp-files); confirm compiler and SDK terms; package all required notices and satisfy the actual license obligations. No such clearance is claimed. The project does not distribute Apple SDKs, streaming client binaries or installed modified extensions.

For source publication, review the complete Git history including old tags, confirm rights in all source and assets, and complete the security gate. The reference texts do not themselves authorize distribution of any third-party executable.
