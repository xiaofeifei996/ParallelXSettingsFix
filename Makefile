THEOS_PACKAGE_SCHEME = roothide
TARGET := iphone:clang:16.5:15.0
ARCHS := arm64 arm64e
THEOS_DEVICE_PATH = /var/jb
THEOS_PLATFORM_NAME = iphone
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = PXSettingsFix
PXSettingsFix_FILES = Tweak.m
PXSettingsFix_FRAMEWORKS = UIKit
PXSettingsFix_PRIVATE_FRAMEWORKS = Preferences
PXSettingsFix_CFLAGS = -fobjc-arc

include $(THEOS_MAKE_PATH)/tweak.mk
