cmake_minimum_required(VERSION 3.22)
project(Gai VERSION 0.1 LANGUAGES C CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Qml Quick QuickControls2 Sql LinguistTools)
qt_standard_project_setup(REQUIRES 6.10)

# ---------------- папки вывода ----------------
set(GAI_BIN_DIR  "${CMAKE_BINARY_DIR}/bin")        # сюда appGai.exe
set(GAI_LIBS_DIR "${GAI_BIN_DIR}/libs")            # сюда модули (*.dll)
set_source_files_properties(qml/Theme.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
set_source_files_properties(qml/Enums.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
# ---------------- исходники головного модуля ----------------
set(CPP_SOURCES
    src/Main.cpp
    src/parse/1.cpp
    src/server/databaseController.cpp
    src/server/databaseController.h
    src/auth/authorization.h
    src/auth/authorization.cpp
    src/auth/hexByArgon2.h
    src/auth/hexByArgon2.cpp
    src/config/appSettings.h
    src/config/appSettings.cpp
    src/config/libsLoader.h
    src/config/libsLoader.cpp
    src/config/languageManager.h
    src/config/languageManager.cpp
    src/server/databaseWorker.h
    src/server/databaseWorker.cpp
    src/server/queryManager.cpp
    src/server/queryManager.h
)
set(APP_ICON_RESOURCE_WINDOWS "${CMAKE_CURRENT_SOURCE_DIR}/app_icon.rc")

set(QML_SOURCES
    qml/Main.qml
    qml/LoginScreen.qml
    qml/General.qml
    qml/ChangePasswordFrame.qml
    qml/SettingsAuthFrame.qml
    qml/modules/documents/ReportPage.qml
    qml/modules/about/AboutPage.qml
    qml/modules/other/SettingsPage.qml
    qml/modules/about/HelpPage.qml
    qml/modules/other/ChangePasswordPage.qml
    qml/modules/DefaultPage.qml
    qml/modules/DateTable.qml
    qml/modules/PanelButton.qml
    qml/modules/QueryPanel.qml
    qml/modules/EditorOverlay.qml
    qml/MenuNode.qml
    qml/StyledMenuItem.qml
    qml/modules/dict/DictionaryPage.qml
    qml/modules/owners/Owners.qml
    qml/Theme.qml
    qml/RecoveryPassword.qml
    qml/modules/owners/CarsPage.qml
    qml/modules/owners/OwnerPicker.qml
    qml/modules/owners/AccidentsPage.qml
)

set(GAI_MODULE_COMMON
    src/include/moduleAPI.h
    src/include/defenitions.h
    src/include/IBackend.h
    src/include/tableModel.h
    src/include/sqlGuard.h)

# ещё не созданные страницы не валят сборку
set(QML_READY "")
foreach(f IN LISTS QML_SOURCES)
    if(EXISTS "${CMAKE_CURRENT_SOURCE_DIR}/${f}")
        list(APPEND QML_READY "${f}")
    else()
        message(STATUS "QML пока нет, пропущен: ${f}")
    endif()
endforeach()

file(GLOB IMAGE_FILES RELATIVE "${CMAKE_CURRENT_SOURCE_DIR}"
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/images/icons/*.svg"
    "${CMAKE_CURRENT_SOURCE_DIR}/*.ico"
    "${CMAKE_CURRENT_SOURCE_DIR}/qml/images/authFrameImage/*.svg"
)

# ================= 1. ГОЛОВНОЙ МОДУЛЬ (.exe) =================
qt_add_executable(appGai ${CPP_SOURCES} ${APP_ICON_RESOURCE_WINDOWS} )

qt_add_qml_module(appGai
    URI Gai
    QML_FILES ${QML_SOURCES}
    RESOURCES ${IMAGE_FILES}
    SOURCES
        ${CPP_SOURCES}
        ${GAI_MODULE_COMMON}
        src/auth/recoveryPasswordBackend.h
        src/auth/recoveryPasswordBackend.cpp
        QML_FILES qml/Enums.qml
        QML_FILES qml/modules/owners/TheftsPage.qml
        qml/modules/owners/InspectionsPage.qml
        QML_FILES qml/StyledComboBox.qml
        QML_FILES qml/modules/owners/CarSearchField.qml
)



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
    libs/docs
    libs/other
    libs/help
    libs/owners
)


target_link_libraries(appGai PRIVATE Qt6::Quick Qt6::QuickControls2 Qt6::Sql)
set_target_properties(appGai PROPERTIES WIN32_EXECUTABLE TRUE)

# ================= 2. МОДУЛЬ СПРАВОЧНИКОВ (REFER.dll) =================
add_library(REFER SHARED
    libs/dicts/dicts.cpp
    libs/dicts/inspectors.cpp
    src/include/ICrudBackend.h
    src/include/inputCheck.h
    src/include/officeExport.h
    ${GAI_MODULE_COMMON}
)
target_include_directories(REFER PRIVATE src/include libs/dicts)
target_link_libraries(REFER PRIVATE Qt6::Core Qt6::Qml)
set_target_properties(REFER PROPERTIES PREFIX "")   # REFER.dll, а не libREFER.dll

# ================= 3. МОДУЛЬ ДОКУМЕНТЫ (DOCS.dll) =================
add_library(DOCS SHARED
    libs/docs/accidents.cpp
    libs/docs/carsMialage50to200.cpp
    libs/docs/overdueInspections.cpp
    libs/docs/rightHandCar.cpp
    libs/docs/stolens.cpp
    src/include/reportBackend.h
    src/include/officeExport.h
    ${GAI_MODULE_COMMON}
)
target_include_directories(DOCS PRIVATE src/include libs/docs)
target_link_libraries(DOCS PRIVATE Qt6::Core Qt6::Qml)
set_target_properties(DOCS PROPERTIES PREFIX "")
set_target_properties(DOCS PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_LIBS_DIR}")
add_dependencies(appGai DOCS)

# ================= 4. МОДУЛЬ РАЗНОЕ (MAIN.dll) =================
# Смена пароля проверяет и создаёт хеши Argon2id, поэтому argon2 собирается и в этот модуль
add_library(MAIN SHARED
    libs/other/changePassword.cpp
    libs/other/changePasswordBackend.h
    libs/other/settings.cpp
    src/auth/hexByArgon2.cpp
    src/auth/hexByArgon2.h
    thirdparty/argon2/src/argon2.c
    thirdparty/argon2/src/core.c
    thirdparty/argon2/src/encoding.c
    thirdparty/argon2/src/ref.c
    thirdparty/argon2/src/thread.c
    thirdparty/argon2/src/blake2/blake2b.c
    ${GAI_MODULE_COMMON}
    libs/other/settingsBackend.h
)
target_include_directories(MAIN PRIVATE
    src/include
    libs/other
    src/auth
    thirdparty/argon2/include
    thirdparty/argon2/src
    thirdparty/argon2/src/blake2
)
target_link_libraries(MAIN PRIVATE Qt6::Core Qt6::Qml)
set_target_properties(MAIN PROPERTIES PREFIX "")
set_target_properties(MAIN PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_LIBS_DIR}")
add_dependencies(appGai MAIN)

# ================= 5. МОДУЛЬ ВЛАДЕЛЬЦЫ (OWNERS.dll) =================
add_library(OWNERS SHARED
    libs/owners/persons.cpp
    libs/owners/company.cpp
    libs/owners/companyCars.cpp
    libs/owners/companyBackend.h
    libs/owners/personCars.cpp
    libs/owners/personLicense.cpp
    libs/owners/personBackend.h
    libs/owners/ownersCommon.h
    src/include/ICrudBackend.h
    src/include/IOwnerBackend.h
    src/include/inputCheck.h
    libs/owners/carsBackend.h
    libs/owners/carsBackend.cpp
    ${GAI_MODULE_COMMON}
    libs/owners/inspectionsBackend.h
    libs/owners/inspectionsBackend.cpp
    libs/owners/theftsBackend.h
    libs/owners/theftsBackend.cpp
    libs/owners/accidentsBackend.h
    libs/owners/accidentsBackend.cpp
)
target_include_directories(OWNERS PRIVATE src/include libs/owners)
target_link_libraries(OWNERS PRIVATE Qt6::Core Qt6::Qml)
set_target_properties(OWNERS PROPERTIES PREFIX "")
set_target_properties(OWNERS PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_LIBS_DIR}")
add_dependencies(appGai OWNERS)

# ================= 3. МОДУЛЬ ДОКУМЕНТЫ (HELP.dll) =================
add_library(HELP SHARED
    libs/help/aboutBackend.h
    libs/help/about.cpp
    libs/help/content.cpp
    src/include/moduleAPI.h
    libs/help/contentBackend.h
)
target_include_directories(HELP PRIVATE src/include libs/help)
target_link_libraries(HELP PRIVATE Qt6::Core Qt6::Qml)
set_target_properties(HELP PROPERTIES PREFIX "")
set_target_properties(HELP PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_LIBS_DIR}")
add_dependencies(appGai HELP)

# ================= размещение бинарников =================
set_target_properties(appGai PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_BIN_DIR}")
set_target_properties(REFER DOCS MAIN HELP OWNERS PROPERTIES RUNTIME_OUTPUT_DIRECTORY "${GAI_LIBS_DIR}")
foreach(cfg IN ITEMS DEBUG RELEASE RELWITHDEBINFO MINSIZEREL)
    set_target_properties(appGai PROPERTIES RUNTIME_OUTPUT_DIRECTORY_${cfg} "${GAI_BIN_DIR}")
    set_target_properties(REFER DOCS MAIN HELP OWNERS PROPERTIES RUNTIME_OUTPUT_DIRECTORY_${cfg} "${GAI_LIBS_DIR}")
endforeach()

# чтобы dll собиралась всегда вместе с exe
add_dependencies(appGai REFER)
add_dependencies(appGai DOCS)
add_dependencies(appGai MAIN)
add_dependencies(appGai HELP)
add_dependencies(appGai OWNERS)

# ================= переводы (QTranslator: .ts -> .qm, qm зашиваются в appGai) =================
# TARGETS: lupdate сканирует исходники exe и всех модулей-DLL, иначе строки из libs/ не попадут в .ts
# Файлы .qm кладутся в ресурсы приложения по пути :/translations/gai_ru.qm и :/translations/gai_en.qm
# Обновить .ts:  cmake --build <build-dir> --target update_translations
# Собрать .qm:   cmake --build <build-dir> --target release_translations (или обычная сборка)
qt_add_translations(appGai
    TARGETS appGai REFER DOCS MAIN HELP OWNERS
    TS_FILES
        translations/gai_ru.ts
        translations/gai_en.ts
        translations/gai_zh.ts
    RESOURCE_PREFIX /translations
)

install(TARGETS appGai RUNTIME DESTINATION .)
install(TARGETS REFER  RUNTIME DESTINATION libs)
install(TARGETS DOCS  RUNTIME DESTINATION libs)
install(TARGETS MAIN  RUNTIME DESTINATION libs)
install(TARGETS HELP  RUNTIME DESTINATION libs)
install(TARGETS OWNERS  RUNTIME DESTINATION libs)