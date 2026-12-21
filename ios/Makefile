TARGET := iphone:clang:9.2:6.1
ARCHS := armv7

include $(THEOS)/makefiles/common.mk

APPLICATION_NAME = ReDeckLegacy43

ReDeckLegacy43_FILES = main.m AppDelegate.m Dashboard.m DeckControls.m DeckMusic.m DeckSpotify.m DeckLyrics.m DeckOBS.m DeckApps.m DeckStats.m DeckClock.m ReDeckAuth.m
ReDeckLegacy43_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics Security
ReDeckLegacy43_CFLAGS = -fno-objc-arc
ReDeckLegacy43_LDFLAGS =

ReDeckLegacy43_CODESIGN_FLAGS = -SEntitlements.plist

include $(THEOS_MAKE_PATH)/application.mk
