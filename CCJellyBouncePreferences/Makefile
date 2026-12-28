THEOS_PACKAGE_SCHEME ?= rootless
TARGET := iphone:clang:16.5:15.0

ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
ARCHS = arm64e
else
ARCHS = arm64 arm64e
endif

include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = CCJellyBouncePreferences
CCJellyBouncePreferences_FILES = CCJBPrefController.m
CCJellyBouncePreferences_INSTALL_PATH = /Library/PreferenceBundles
CCJellyBouncePreferences_CFLAGS = -fobjc-arc
CCJellyBouncePreferences_FRAMEWORKS = UIKit
CCJellyBouncePreferences_PRIVATE_FRAMEWORKS = Preferences
include $(THEOS_MAKE_PATH)/bundle.mk
