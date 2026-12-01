TARGET = iphone:clang:16.5:15.0
ARCHS = arm64
INSTALL_PATH = /Applications
APPLICATION_NAME = FFExternal

FFExternal_FILES = main.m AppDelegate.m FFCore.m FFOverlay.m FFUI.m FFLog.m
FFExternal_FRAMEWORKS = UIKit AVKit AVFoundation GameController CoreText QuartzCore IOKit CoreVideo CoreMedia
FFExternal_PRIVATE_FRAMEWORKS = SpringBoardServices
FFExternal_CODESIGN_FLAGS = -Sentitlements.plist
FFExternal_CFLAGS = -fobjc-arc -fno-modules -Wno-everything
FFExternal_LDFLAGS = -Wl,-platform_version,ios,15.0,16.5

include $(THEOS)/makefiles/common.mk
include $(THEOS)/makefiles/application.mk
