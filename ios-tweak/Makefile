include $(THEOS)/makefiles/common.mk

TWEAK_NAME = TencentBilliards
TencentBilliards_FILES = TencentBilliards.xm KAlertLicense.m
TencentBilliards_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics Security
TencentBilliards_CFLAGS = -fobjc-arc -std=c++17 -Wno-unused-parameter
TencentBilliards_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 pocket 2>/dev/null || true"
