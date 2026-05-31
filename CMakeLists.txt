cmake_minimum_required(VERSION 3.16)

project(sizectorcameraproject2 VERSION 0.1 LANGUAGES CXX)

set(CMAKE_AUTOMOC ON)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

# === 第三方库配置 ===
# set(MP_LIB_ROOT ${CMAKE_CURRENT_SOURCE_DIR}/threelibrary/mplibrary)

# 现代 CMake 引入第三方库的标准姿势
# add_library(mplibrary SHARED IMPORTED)
# set_target_properties(mplibrary PROPERTIES
#     IMPORTED_IMPLIB "${MP_LIB_ROOT}/lib/MPSizectorS_API.lib"
#     IMPORTED_LOCATION "${MP_LIB_ROOT}/bin/MPSizectorS_API.dll"
#     INTERFACE_INCLUDE_DIRECTORIES "${MP_LIB_ROOT}/include"
# )

# find_package(Qt6 6.2 COMPONENTS Quick REQUIRED)
find_package(Qt6 COMPONENTS Quick Core Gui Quick3D QuickControls2 REQUIRED)
find_package(Python3 COMPONENTS Interpreter QUIET)

qt_add_executable(appsizectorcameraproject2
    main.cpp
)

# 解决QTP0001警告
# 加上下面这两行，警告立刻消失
qt_policy(SET QTP0001 NEW)
# set(QT_QML_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml)

qt_add_qml_module(appsizectorcameraproject2
    URI sizectorcameraproject2
    VERSION 1.0
    QML_FILES main.qml
    # QML_FILES CameraControls.qml
    # SOURCES cameracontrol.h cameracontrol.cpp
    QML_FILES Port.qml
    QML_FILES Node.qml
    QML_FILES ParamEditor.qml
    QML_FILES NodeMenu.qml
    SOURCES nodemodel.h nodemodel.cpp
    SOURCES connectionmodel.h connectionmodel.cpp
    QML_FILES ConnectionCurve.qml
    SOURCES workflowmanager.h workflowmanager.cpp
    SOURCES workflowdocumentmanager.h workflowdocumentmanager.cpp
    SOURCES graphruntime.h
    SOURCES graphsnapshot.h
    SOURCES localexecutionworker.h localexecutionworker.cpp
    SOURCES runtimecontract.h runtimecontract.cpp
    SOURCES modelpreflightvalidator.h modelpreflightvalidator.cpp
    SOURCES executionplan.h
    SOURCES graphcompiler.h graphcompiler.cpp
    SOURCES localcppruntime.h localcppruntime.cpp
    SOURCES graphexecutor.h graphexecutor.cpp
    SOURCES datatyperegistry.h datatyperegistry.cpp
    SOURCES runtimevalue.h runtimevalue.cpp
    SOURCES executioncache.h executioncache.cpp
    SOURCES nodeexecutionbackend.h
    SOURCES localcppbackend.h localcppbackend.cpp
    SOURCES pythonbackendclient.h pythonbackendclient.cpp
    SOURCES pythonbackendsession.h pythonbackendsession.cpp
    SOURCES nodeexecutor.h
    SOURCES nodefactory.cpp
    SOURCES executors/executorhelpers.h
    SOURCES executors/imageexecutors.h executors/imageexecutors.cpp
    SOURCES previewimageprovider.h previewimageprovider.cpp
    SOURCES noderegistry.h noderegistry.cpp
    SOURCES pluginregistry.h pluginregistry.cpp
    SOURCES modelresourcecatalog.h modelresourcecatalog.cpp
    SOURCES workflowtemplatecatalog.h workflowtemplatecatalog.cpp
    SOURCES workspacepaths.h workspacepaths.cpp
    # RESOURCES resources.qrc
)

# 添加独立的资源文件
qt_add_resources(appsizectorcameraproject2 "config_resources"
    PREFIX "/config"
    FILES
        nodes_config.json
)

# Qt for iOS sets MACOSX_BUNDLE_GUI_IDENTIFIER automatically since Qt 6.1.
# If you are developing for iOS or macOS you should consider setting an
# explicit, fixed bundle identifier manually though.
set_target_properties(appsizectorcameraproject2 PROPERTIES
#    MACOSX_BUNDLE_GUI_IDENTIFIER com.example.appsizectorcameraproject2
    MACOSX_BUNDLE_BUNDLE_VERSION ${PROJECT_VERSION}
    MACOSX_BUNDLE_SHORT_VERSION_STRING ${PROJECT_VERSION_MAJOR}.${PROJECT_VERSION_MINOR}
    MACOSX_BUNDLE TRUE
    WIN32_EXECUTABLE TRUE
)

target_link_libraries(appsizectorcameraproject2
    PRIVATE Qt6::Quick Qt6::Core Qt6::Gui Qt6::Quick3D Qt6::QuickControls2)

target_compile_definitions(appsizectorcameraproject2
    PRIVATE SIZ_PROJECT_SOURCE_DIR="${CMAKE_CURRENT_SOURCE_DIR}")

if(Python3_Interpreter_FOUND)
    add_custom_target(validate_workflows
        COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/tools/validate_workflows.py
        WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
        COMMENT "Validating bundled workflow JSON files")
endif()

# 链接时只需要写这一个名字，CMake 会自动处理头文件路径和 lib 链接
# target_link_libraries(appsizectorcameraproject2 PRIVATE mplibrary)

include(GNUInstallDirs)
install(TARGETS appsizectorcameraproject2
    BUNDLE DESTINATION .
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR})
