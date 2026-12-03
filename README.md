Archived, since newer Hybrid comes as an AppImage (https://github.com/Selur/HybridDeploy) which comes with the filters, which are taken from pip.

These build scripts are for Ubuntu 24.04 LTS and Debian Sid (in future the coming Debian 13) tested only.
The used Python version is Python 3.12.
Scripts are rewritten.They are slightly more modular. German and English messages were added.

1. hybrid-vapoursynth-addon
Adding Vapoursynth and plugins to Hybrid
2. extract the folder to a temporary folder
3. make the build-vapoursynth.sh script executable `chmod +x build-vapoursynth.sh` and run it.
4. When it's finished add:
    ```
    export LD_LIBRARY_PATH=~/opt/vapoursynth/lib
    export PYTHONPATH=~/opt/vapoursynth/lib/python3.12/site-packages
    export PATH="~/opt/vapoursynth/bin:$PATH"
    export PATH="~/.local/bin:$PATH"
    ```
  to your `~/.profile`- and `~/.bashrc` -file, close the terminal and open a new terminal, best use absolute paths.
  
  Side notes:
  * depending on the used Python version you need to adjust it to _pyhton3.12_ accordingly and if you changed the default paths inside the config.txt youe need to adjust them here too.
  
5. Calling `vspipe --version` should output something like:
    ```
    VapourSynth Video Processing Library
    Copyright (c) 2012-2024 Fredrik Mellbin
    Core R70
    API R4.1
    API R3.6
    Options: -
    ```
6. reboot your system.
(`vspipe --version` should now work without having to enter the export calls)
7. make the build-plugins.sh executable `chmod +x build-plugins.sh` and run it (this will take quite a while).
   `./build-plugins.sh mvtools` builds only one plugin. The build logs are written to `logs/`.

Now Hybrid will be able to use Vapoursynth.

## Pinned plugin versions (`plugins.lock`)

Plugin repositories keep moving: many of them switched in 2026 to Python-wheel builds that need VapourSynth R74+, a newer meson or FFmpeg 8, and then fail to build here.
So every source the plugin scripts download is pinned in `plugins.lock`, one line per source:

```
https://github.com/dubhater/vapoursynth-mvtools  bdf389fc0e1ec4d260d3372aafb92f31f43a0bf8  # a commit
https://github.com/vapoursynth/bestsource        R16                                       # or a tag / branch
http://www.avisynth.nl/users/vcmohan/vcm/vcm_src.7z  sha256:aa608f...                     # downloaded files
```

* `./build-plugins.sh` checks out exactly the pinned tag or commit (and the submodules that commit references) and verifies the checksum of downloaded files.
* A source without a pin (e.g. a newly added plugin) is built from upstream HEAD and, if the plugin builds, its commit is appended to `plugins.lock`.
* `./build-plugins.sh --update [plugin]` ignores the pins, builds from upstream HEAD and writes the new commits of the plugins that built successfully into `plugins.lock`. Plugins that fail keep their old pin, so updating is safe to try.
* To pin by hand, edit the line (full commit ids are best, since tags can move).

Inside a plugin script, use `ghdl`/`mkgh`/`retry_git_clone` for git sources and `fetch_file` for downloads, so the lock applies to them.
