TARGET = iphone:clang:16.5:15.0
ARCHS = arm64
INSTALL_PATH = /Applications
APPLICATION_NAME = FFExternal

FFExternal_FRAMEWORKS = UIKit AVKit AVFoundation GameController CoreText QuartzCore IOKit CoreVideo
FFExternal_PRIVATE_FRAMEWORKS = SpringBoardServices
FFExternal_CODESIGN_FLAGS = -Sentitlements.plist
FFExternal_CFLAGS = -fobjc-arc -Wno-everything

include $(THEOS)/makefiles/common.mk
include $(THEOS)/makefiles/application.mk
