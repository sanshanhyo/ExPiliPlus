#!/bin/bash -e

## Dependency versions

v_ndk=28.2.13676358

v_libass=0.17.4
v_harfbuzz=12.3.0
v_fribidi=1.0.16
v_freetype=2-14-1
v_mbedtls=3.6.5
v_libplacebo=7.351.0
v_dav1d=1.5.3
v_ffmpeg=8.0.1
v_mpv=0.41.0
v_libwebp=1.6.0


dep_ffmpeg=(mbedtls dav1d libwebp)
dep_libass=(freetype fribidi harfbuzz)
dep_mpv=(ffmpeg libass libplacebo)
