// The event-loop callback only forwards an opaque mpv handle to Dart.
// Keep this declaration equivalent to mpv's public client.h without coupling
// this standalone library to a particular libmpv build or C++ runtime.
#ifndef EXPILIPLUS_MPV_HANDLE_H_
#define EXPILIPLUS_MPV_HANDLE_H_

typedef struct mpv_handle mpv_handle;

#endif
