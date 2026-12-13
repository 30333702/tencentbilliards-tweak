include $(THEOS)/makefiles/common.mk

# 目标：iOS 15.0+ / arm64（与原样本 min iOS 15.0 对齐，避开 arm64e<14 与 iOS11 API 警告）
TARGET = iphone:clang:15.0:15.0
ARCHS = arm64

TWEAK_NAME = TencentBilliards
TencentBilliards_FILES = TencentBilliards.xm KAlertLicense.m
TencentBilliards_FRAMEWORKS = UIKit Foundation QuartzCore CoreGraphics Security
TencentBilliards_CFLAGS = -fobjc-arc -Wno-unused-parameter
TencentBilliards_LIBRARIES = substrate

include $(THEOS_MAKE_PATH)/tweak.mk

after-install::
	install.exec "killall -9 pocket 2>/dev/null || true"
