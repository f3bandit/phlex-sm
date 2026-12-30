cmake_minimum_required(VERSION 3.21)
project(phlex-sm VERSION 0.5.3 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.8 REQUIRED COMPONENTS Core Gui Quick QuickControls2 Network Svg DBus)
find_package(PkgConfig REQUIRED)
pkg_check_modules(MPV REQUIRED IMPORTED_TARGET mpv)
pkg_check_modules(SDL2 REQUIRED IMPORTED_TARGET sdl2)

qt_standard_project_setup(REQUIRES 6.8)

qt_add_executable(phlex-sm
    src/main.cpp
    src/mpvitem.cpp src/mpvitem.h
    src/gamepad.cpp src/gamepad.h
    src/plexapi.cpp src/plexapi.h
    src/imagecache.cpp src/imagecache.h
    src/screensaver.cpp src/screensaver.h
    src/protectedplayer.cpp src/protectedplayer.h
    src/updater.cpp src/updater.h
    src/appinfo.h
)

file(GLOB_RECURSE QML_FILES RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} qml/*.qml qml/*.js)
file(GLOB_RECURSE ASSET_FILES RELATIVE ${CMAKE_CURRENT_SOURCE_DIR} assets/*)
# every QML file sits at the module's root in the resources (one flat namespace, no per-folder imports),
# whatever folder it is kept in here
foreach(f IN LISTS QML_FILES)
    get_filename_component(n "${f}" NAME)
    set_source_files_properties("${f}" PROPERTIES QT_RESOURCE_ALIAS "${n}")
endforeach()
set_source_files_properties(qml/Theme.qml qml/Nav.qml qml/Api.qml qml/Prefs.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)

qt_add_qml_module(phlex-sm
    URI Player
    VERSION 1.0
    QML_FILES ${QML_FILES}
    RESOURCES ${ASSET_FILES}
)

target_include_directories(phlex-sm PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_compile_definitions(phlex-sm PRIVATE APP_VERSION="${PROJECT_VERSION}")
target_link_libraries(phlex-sm PRIVATE
    Qt6::Core Qt6::Gui Qt6::Quick Qt6::QuickControls2 Qt6::Network Qt6::Svg Qt6::DBus
    PkgConfig::MPV PkgConfig::SDL2)

install(TARGETS phlex-sm RUNTIME DESTINATION bin)
