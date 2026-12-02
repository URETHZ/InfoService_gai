cmake_minimum_required(VERSION 3.22)
project(Gai VERSION 0.1 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Qml Quick QuickControls2 Sql)
qt_standard_project_setup(REQUIRES 6.10)

# ---------------- папки вывода ----------------
set(GAI_BIN_DIR  "${CMAKE_BINARY_DIR}/bin")        # сюда appGai.exe
set(GAI_LIBS_DIR "${GAI_BIN_DIR}/libs")            # сюда модули (*.dll)

# ---------------- исходники головного модуля ----------------
set(CPP_SOURCES
    src/Main.cpp
    src/parse/1.cpp
    src/server/databaseController.cpp
    src/server/databaseController.h
)

set(QML_SOURCES
    qml/Main.qml
    qml/LoginScreen.qml
    qml/General.qml
    qml/ChangePasswordFrame.qml
    qml/SettingsAuthFrame.qml
    qml/modules/documents/DtpForm.qml
    qml/modules/documents/MileageReportPage.qml
    qml/modules/documents/OverdueInspectionPage.qml
    qml/modules/documents/StolenCarsPage.qml
    qml/modules/documents/RightHandCarsPage.qml
    qml/modules/about/AboutPage.qml
    qml/modules/other/SettingsPage.qml
    qml/modules/about/HelpPage.qml
    qml/modules/other/ChangePasswordPage.qml
    qml/modules/DefaultPage.qml
    qml/MenuNode.qml
    qml/StyledMenuItem.qml
    qml/modules/dict/DictionaryPage.qml
)

# ещё не созданные страницы не валят сборку
set(QML_READY "")
foreach(f IN LISTS QML_SOURCES)
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/${f}")
        list(APPEND QML_READY "${f}")
    else()
        message(STATUS "QML пока нет, пропущен: ${f}")
    endif()
endforeach()
set(QML_SOURCES ${QML_READY})

file(GLOB IMAGE_FILES RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/images/icons/*.svg"
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/images/authFrameImage/*.svg"
)

# ================= 1. ГОЛОВНОЙ МОДУЛЬ (.exe) =================
qt_add_executable(appGai ${CPP_SOURCES})

qt_add_qml_module(appGai
    URI Gai
    QML_FILES ${QML_SOURCES}
    RESOURCES ${IMAGE_FILES}
    SOURCES
        src/auth/authorization.h
        src/auth/authorization.cpp
        src/auth/hexByArgon2.h
        src/auth/hexByArgon2.cpp
        src/config/appSettings.h
        src/config/appSettings.cpp
        src/config/libsLoader.h
        src/config/libsLoader.cpp
        src/server/databaseWorker.h
        src/server/databaseWorker.cpp
        src/include/moduleAPI.h
        src/server/queryManager.cpp
        src/server/queryManager.h
        src/include/defenitions.h
)
# ВНИМАНИЕ: IDictionaryBackend.h и tableModel_Dictionary.h здесь НЕ указываем —
# они уходят в модуль, иначе moc/vtable продублируются в exe и dll.

target_sources(appGai PRIVATE
    thirdparty/argon2/src/argon2.c
    thirdparty/argon2/src/core.c
    thirdparty/argon2/src/encoding.c
    thirdparty/argon2/src/ref.c
    thirdparty/argon2/src/thread.c
    thirdparty/argon2/src/blake2/blake2b.c
    thirdparty/argon2/include/argon2.h
)

target_include_directories(appGai PRIVATE
    thirdparty/argon2/include
    thirdparty/argon2/src
    thirdparty/argon2/src/blake2
    src/auth
    src/server
    src/lib
    src/parse
    src/config
    src/include
    libs
    libs/dicts
)

target_link_libraries(appGai PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Sql)
set_target_properties(appGai PROPERTIES WIN32_EXECUTABLE TRUE)

# ================= 2. МОДУЛЬ СПРАВОЧНИКОВ (REFER.dll) =================
add_library(REFER SHARED
    libs/dicts/towns.cpp
    libs/dicts/tableModel_Dictionary.h
    src/include/IDictionaryBackend.h
    src/include/sqlGuard.h
    src/include/moduleAPI.h
)
target_include_directories(REFER PRIVATE src/include libs/dicts)
target_link_libraries(REFER PRIVATE Qt6::Core Qt6::Qml)
set_target_properties(REFER PROPERTIES PREFIX "")   # REFER.dll, а не libREFER.dll

# ================= 3. МОДУЛЬ ДОКУМЕНТОВ (когда будет код) =================
# add_library(REPORT SHARED
#     libs/docs/any.cpp
#     src/include/moduleAPI.h
# )
# target_include_directories(REPORT PRIVATE src/include libs/docs)
# target_link_libraries(REPORT PRIVATE Qt6::Core Qt6::Qml)
# set_target_properties(REPORT PROPERTIES PREFIX "")
# set_target_properties(REPORT PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_LIBS_DIR}")
# add_dependencies(appGai REPORT)

# ================= размещение бинарников =================
set_target_properties(appGai PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_BIN_DIR}")
set_target_properties(REFER  PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_LIBS_DIR}")
foreach(cfg IN ITEMS DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
    set_target_properties(appGai PROPERTIES RUNTIME_OUTPUT_DIRECTORY_${cfg} "${GAI_BIN_DIR}")
    set_target_properties(REFER  PROPERTIES RUNTIME_OUTPUT_DIRECTORY_${cfg} "${GAI_LIBS_DIR}")
endforeach()

# чтобы dll собиралась всегда вместе с exe
add_dependencies(appGai REFER)

install(TARGETS appGai RUNTIME DESTINATION .)
install(TARGETS REFER  RUNTIME DESTINATION libs)