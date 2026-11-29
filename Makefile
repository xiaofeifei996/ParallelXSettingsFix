TARGET := iphone:clang:16.5:15.0
ARCHS := arm64
THEOS_DEVICE_PATH = /var/jb
THEOS_PLATFORM_NAME = iphone
include $(THEOS)/makefiles/common.mk

TWEAK_NAME = PXSettingsFix
PXSettingsFix_FILES = Tweak.x
PXSettingsFix_FRAMEWORKS = UIKit
PXSettingsFix_PRIVATE_FRAMEWORKS = Preferences
PXSettingsFix_CFLAGS = -fobjc-arc
# Resolve substrate symbols at runtime instead of recording an absolute
# /Library/Frameworks/CydiaSubstrate path, which RootHide cannot resolve
# inside the sandboxed Preferences process.
PXSettingsFix_LDFLAGS = -Wl,-undefined,dynamic_lookup

include $(THEOS_MAKE_PATH)/tweak.mk
