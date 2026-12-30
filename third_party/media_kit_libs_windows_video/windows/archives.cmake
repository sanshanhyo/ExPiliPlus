# Pinned x64 media runtime. Resolve headers at configure time so parallel
# builds never race an ALL target which has not extracted the SDK yet.
set(LIBMPV_ARCHIVE "${CMAKE_CURRENT_LIST_DIR}/artifacts/mpv-dev-x86_64-20260607-git-43b14a4.7z")
set(LIBMPV_SHA256 "4efaccac571b390ba12db822a0acb50a89e9ccf0797827ca0d3b223341ceff52")
set(ANGLE_ARCHIVE "${CMAKE_BINARY_DIR}/ANGLE.7z")
set(ANGLE_SHA256 "cc5911bb15d596fd5a2b362613ad35b7093b427117269a7359054a65746a5f9a")
set(LIBMPV_SRC "${CMAKE_BINARY_DIR}/libmpv")
set(ANGLE_SRC "${CMAKE_BINARY_DIR}/ANGLE")

function(extract_runtime archive sha256 destination)
  file(SHA256 "${archive}" actual)
  if(NOT actual STREQUAL sha256)
    message(FATAL_ERROR "Unexpected SHA-256 for ${archive}")
  endif()
  file(MAKE_DIRECTORY "${destination}")
  execute_process(
    COMMAND "${CMAKE_COMMAND}" -E tar xf "${archive}"
    WORKING_DIRECTORY "${destination}"
    RESULT_VARIABLE result
  )
  if(NOT result STREQUAL "0")
    message(FATAL_ERROR "Could not extract ${archive}: ${result}")
  endif()
endfunction()

extract_runtime("${LIBMPV_ARCHIVE}" "${LIBMPV_SHA256}" "${LIBMPV_SRC}")
if(NOT EXISTS "${ANGLE_ARCHIVE}")
  file(DOWNLOAD
    "https://github.com/alexmercerind/flutter-windows-ANGLE-OpenGL-ES/releases/download/v1.0.1/ANGLE.7z"
    "${ANGLE_ARCHIVE}.tmp" EXPECTED_HASH "SHA256=${ANGLE_SHA256}" TLS_VERIFY ON
  )
  file(RENAME "${ANGLE_ARCHIVE}.tmp" "${ANGLE_ARCHIVE}")
endif()
extract_runtime("${ANGLE_ARCHIVE}" "${ANGLE_SHA256}" "${ANGLE_SRC}")
