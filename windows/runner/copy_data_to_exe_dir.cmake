# Copy Flutter data (flutter_assets, icudtl.dat, app.so) to exe dir for standalone run.
# Invoked from POST_BUILD with -DDATA_DEST=... -DICU_SRC=... -DASSETS_SRC=... -DAOT_SRC=... -DIS_DEBUG=...
cmake_minimum_required(VERSION 3.14)
if(NOT DATA_DEST OR NOT ICU_SRC OR NOT ASSETS_SRC)
  message(FATAL_ERROR "copy_data_to_exe_dir.cmake requires DATA_DEST, ICU_SRC, ASSETS_SRC")
endif()
file(MAKE_DIRECTORY "${DATA_DEST}")
file(COPY "${ICU_SRC}" DESTINATION "${DATA_DEST}" RENAME "icudtl.dat")
file(COPY "${ASSETS_SRC}" DESTINATION "${DATA_DEST}")
if(NOT IS_DEBUG AND AOT_SRC AND EXISTS "${AOT_SRC}")
  file(COPY "${AOT_SRC}" DESTINATION "${DATA_DEST}" RENAME "app.so")
endif()
