#-----------------------------------------------------------------------------------------------#
# LED Slate                                                                                     #
#                                                                                               #
#   The LED Slate user interface (Qt Quick) on top of the OpenRGB back end.                     #
#   Included from OpenRGB.pro with a single line, so upstream merges stay small.                #
#                                                                                               #
#   SPDX-License-Identifier: GPL-2.0-or-later                                                   #
#-----------------------------------------------------------------------------------------------#

QT      += quick qml quickcontrols2 svg
DEFINES += LEDSLATE_UI

INCLUDEPATH +=                                                                                  \
    $$PWD/src                                                                                   \

HEADERS +=                                                                                      \
    $$PWD/src/LedSlateApp.h                                                                     \
    $$PWD/src/Backend.h                                                                         \
    $$PWD/src/DeviceModel.h                                                                     \
    $$PWD/src/EffectEngine.h                                                                    \
    $$PWD/src/Diagnostics.h                                                                     \
    $$PWD/src/SingleInstance.h                                                                  \

SOURCES +=                                                                                      \
    $$PWD/src/LedSlateApp.cpp                                                                   \
    $$PWD/src/Backend.cpp                                                                       \
    $$PWD/src/DeviceModel.cpp                                                                   \
    $$PWD/src/EffectEngine.cpp                                                                  \
    $$PWD/src/Diagnostics.cpp                                                                   \
    $$PWD/src/SingleInstance.cpp                                                                \

RESOURCES +=                                                                                    \
    $$PWD/ledslate.qrc                                                                          \

win32:RC_ICONS = $$PWD/branding/ledslate.ico
TARGET = LEDSlate

win32:LIBS += -lshell32
