include $(GNUSTEP_MAKEFILES)/common.make

# UDCode's RDL extension bundle, built only where UDCode's SDK is installed.
BUNDLE_NAME = RDL
BUNDLE_EXTENSION = .bundle
RDL_PRINCIPAL_CLASS = RDLExtension
RDL_NEEDS_GUI = yes
RDL_STANDARD_INSTALL = no
# RDLKitUI compiled in rather than linked: Windows would not find a library's
# DLL inside the bundle.
include ../RDLKitUI/files.make
RDL_OBJC_FILES = \
  RDLExtension.m \
  RDLEditorViewController.m \
  RDLTextDiff.m \
  $(addprefix ../RDLKitUI/,$(RDLKITUI_OBJC_FILES))
RDL_RESOURCE_FILES = \
  Resources/LanguageInfo.plist \
  RDLEditor.xib \
  RDLEditorMenus.xib \
  $(addprefix ../RDLKitUI/,$(RDLKITUI_RESOURCE_FILES))
RDL_OBJCFLAGS += -fobjc-arc -fblocks -Wall -Werror=logical-not-parentheses
ifeq ($(OS),Windows_NT)
RDL_CPPFLAGS += -DRDLKITUI_EXPORT=extern
endif
RDL_INCLUDE_DIRS = -I../RDLKitUI -I../RDLKitUI/ThirdParty/DMTabBar -I../RDLKit -I../RDLKit/MiniVB
RDL_LIB_DIRS += -L../RDLKit/$(GNUSTEP_OBJ_DIR)
# UDCode supplies its own libraries on Linux; a Windows DLL must link all it uses.
RDL_BUNDLE_LIBS += -lRDLKit -ldispatch
ifneq ($(OS),Windows_NT)
RDL_LDFLAGS += -Wl,-rpath,'$$ORIGIN'
else
RDL_BUNDLE_LIBS += -lUDCodeKit -lUDPieceTable -lLSPKit -lgnustep-gui -lgnustep-base -lobjc
endif

ifeq ($(SANITIZE),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=address -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=address
endif

include $(GNUSTEP_MAKEFILES)/bundle.make
