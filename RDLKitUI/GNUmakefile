# RDLKitUI on GNUstep: the embeddable report viewer and designer library.
include $(GNUSTEP_MAKEFILES)/common.make

LIBRARY_NAME = RDLKitUI
RDLKitUI_NEEDS_GUI = yes
RDLKitUI_INTERFACE_VERSION = 0
# XIBs go where -[NSBundle bundleForClass:] looks for a library's resources.
RDLKitUI_HAS_RESOURCE_BUNDLE = yes
RDLKitUI_OBJCFLAGS += -fobjc-arc -Wall -Werror=logical-not-parentheses
# Windows DLLs export only what is marked; RDLKITUI_EXPORT is dllexport while building.
ifeq ($(OS),Windows_NT)
RDLKitUI_CPPFLAGS += "-DRDLKITUI_EXPORT=__declspec(dllexport) extern"
endif
RDLKitUI_INCLUDE_DIRS += -I../RDLKit -I../RDLKit/MiniVB -IThirdParty/DMTabBar
ADDITIONAL_LIB_DIRS += -L../RDLKit/$(GNUSTEP_OBJ_DIR)
RDLKitUI_LIBRARIES_DEPEND_UPON += -lRDLKit -ldispatch $(GUI_LIBS) $(FND_LIBS) $(OBJC_LIBS)

RDLKitUI_HEADER_FILES = \
  RDLKitUI.h \
  RDLReportDataSource.h \
  RDLReportViewController.h \
  RDLReportViewerWindowController.h \
  RDLReportDesigner.h \
  RDLReportDesignerWindowController.h

include files.make
RDLKitUI_OBJC_FILES = $(RDLKITUI_OBJC_FILES)
RDLKitUI_RESOURCE_FILES = $(RDLKITUI_RESOURCE_FILES)

ifeq ($(SANITIZE),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=address -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=address
endif
ifeq ($(UBSAN),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=undefined -fno-omit-frame-pointer -g
ADDITIONAL_CFLAGS += -fsanitize=undefined -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=undefined
endif

include $(GNUSTEP_MAKEFILES)/library.make
