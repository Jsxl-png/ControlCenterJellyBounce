# 控制中心果冻弹跳 — 作者 Pgg
# 无根 (rootless):  make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=rootless
# 隐根 (roothide):  make package FINALPACKAGE=1 THEOS_PACKAGE_SCHEME=roothide
# 隐根需要 roothide/theos 分支；无根用官方 Theos 或 roothide/theos 均可。

THEOS_PACKAGE_SCHEME ?= rootless
TARGET := iphone:clang:16.5:15.0
INSTALL_TARGET_PROCESSES = SpringBoard

ifeq ($(THEOS_PACKAGE_SCHEME),roothide)
ARCHS = arm64e
else
ARCHS = arm64 arm64e
endif

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = CCJellyBounce
CCJellyBounce_FILES = Tweak.x
CCJellyBounce_CFLAGS = -fobjc-arc -Wno-deprecated-declarations
CCJellyBounce_FRAMEWORKS = UIKit QuartzCore
include $(THEOS_MAKE_PATH)/tweak.mk

SUBPROJECTS += CCJellyBouncePreferences
include $(THEOS_MAKE_PATH)/aggregate.mk

# Ensure the maintainer script stays executable in the package even if
# file modes were normalized during upload.
internal-stage::
	mkdir -p "$(THEOS_STAGING_DIR)/DEBIAN"
	cp layout/DEBIAN/postinst "$(THEOS_STAGING_DIR)/DEBIAN/postinst"
	chmod 755 "$(THEOS_STAGING_DIR)/DEBIAN/postinst"
