include_guard(GLOBAL)

# An explicit, hash-pinned runtime can be used when the host lacks the optional
# Metal build tools. The source build remains the default.
function(snow_shot_import_prebuilt_ocr target executable expected_sha256)
    if(NOT APPLE OR NOT CMAKE_OSX_ARCHITECTURES MATCHES "^(arm64|x86_64)$")
        message(FATAL_ERROR "Prebuilt OCR requires a single macOS architecture")
    endif()
    string(LENGTH "${expected_sha256}" _hash_length)
    if(NOT IS_ABSOLUTE "${executable}" OR NOT EXISTS "${executable}" OR
       NOT _hash_length EQUAL 64 OR NOT expected_sha256 MATCHES "^[0-9a-fA-F]+$")
        message(FATAL_ERROR "Prebuilt OCR requires an absolute executable and SHA-256")
    endif()
    file(SHA256 "${executable}" _actual_hash)
    string(TOLOWER "${expected_sha256}" _expected_hash)
    if(NOT _actual_hash STREQUAL _expected_hash)
        message(FATAL_ERROR "Prebuilt OCR SHA-256 does not match")
    endif()
    file(STRINGS "${SNOW_SHOT_CAPTURE_CRATES_DIR}/crates/snow-ocr-process/Cargo.toml"
        _version_line REGEX "^version = \"[^\"]+\"")
    string(REGEX MATCH "\"([^\"]+)\"" _version_match "${_version_line}")
    set(_version "${CMAKE_MATCH_1}")
    file(STRINGS "${SNOW_SHOT_CAPTURE_CRATES_DIR}/crates/snow-ocr-process/src/protocol.rs"
        _protocol_line REGEX "^pub const VERSION:")
    string(REGEX MATCH "=[ \t]*([0-9]+)" _protocol_match "${_protocol_line}")
    set(_protocol "${CMAKE_MATCH_1}")
    if(NOT _version_match OR NOT _protocol_match)
        message(FATAL_ERROR "Could not read the source OCR version and protocol")
    endif()
    if(CMAKE_OSX_ARCHITECTURES STREQUAL "arm64")
        set(_architecture aarch64)
    else()
        set(_architecture x86_64)
    endif()
    execute_process(COMMAND "${executable}" --version TIMEOUT 10
        RESULT_VARIABLE _result OUTPUT_VARIABLE _reported ERROR_VARIABLE _error
        OUTPUT_STRIP_TRAILING_WHITESPACE)
    if(NOT _result EQUAL 0 OR NOT _reported STREQUAL
       "snow-ocr-process ${_version} macos-${_architecture} protocol ${_protocol}")
        message(FATAL_ERROR "Prebuilt OCR version, architecture or protocol does not match: ${_reported} ${_error}")
    endif()
    set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${executable}")
    add_executable(${target} IMPORTED GLOBAL)
    set_target_properties(${target} PROPERTIES
        IMPORTED_LOCATION "${executable}"
        SNOW_RUST_MANIFEST_DIR "${SNOW_SHOT_CAPTURE_CRATES_DIR}"
        SNOW_RUST_PACKAGE snow-ocr-process
        SNOW_RUST_TARGET "${SNOW_RUST_TARGET}"
        SNOW_RUST_TOOLCHAIN "${SNOW_SHOT_OCR_TOOLCHAIN}"
        SNOW_RUST_FEATURES "${SNOW_SHOT_OCR_PROCESS_FEATURES}")
    add_custom_target(${target}_build)
    message(STATUS "Using hash-verified prebuilt OCR: ${_reported} (${_actual_hash})")
endfunction()
