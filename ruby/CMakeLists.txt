# OpenStudio Ruby components

add_subdirectory(interpreter)
add_subdirectory(bindings)
add_subdirectory(module)
if(NOT BUILD_ALT_RUBY_BINDINGS_ONLY)
  add_subdirectory(engine)
endif()
add_subdirectory(test)
