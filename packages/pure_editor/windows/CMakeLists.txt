# Native code for Windows: files dropped on the app (WM_DROPFILES) for
# EditorView. The clipboard is reached from Dart (dart:ffi).
cmake_minimum_required(VERSION 3.14)

set(PROJECT_NAME "pure_editor")
project(${PROJECT_NAME} LANGUAGES CXX)

cmake_policy(VERSION 3.14...3.25)

set(PLUGIN_NAME "pure_editor_plugin")

add_library(${PLUGIN_NAME} SHARED
  "include/pure_editor/pure_editor_plugin_c_api.h"
  "pure_editor_plugin.cpp"
)

apply_standard_settings(${PLUGIN_NAME})
set_target_properties(${PLUGIN_NAME} PROPERTIES
  CXX_VISIBILITY_PRESET hidden)
target_compile_definitions(${PLUGIN_NAME} PRIVATE FLUTTER_PLUGIN_IMPL)
target_include_directories(${PLUGIN_NAME} INTERFACE
  "${CMAKE_CURRENT_SOURCE_DIR}/include")
target_link_libraries(${PLUGIN_NAME} PRIVATE flutter flutter_wrapper_plugin shell32)

set(pure_editor_bundled_libraries
  ""
  PARENT_SCOPE
)
