# ReportHost on GNUstep, against the libraries in the tree; `make self-test` runs it.
include $(GNUSTEP_MAKEFILES)/common.make

TOOL_NAME = ReportHost
ReportHost_NEEDS_GUI = yes
ReportHost_OBJC_FILES = ReportHost.m
ReportHost_OBJCFLAGS += -fobjc-arc -Wall
# MiniVB's headers sit beside RDLKit.h once installed, but in MiniVB/ here.
ReportHost_INCLUDE_DIRS += -I../.. -I../../RDLKit -I../../RDLKit/MiniVB
ADDITIONAL_LIB_DIRS += -L../../RDLKit/$(GNUSTEP_OBJ_DIR) -L../../RDLKitUI/$(GNUSTEP_OBJ_DIR)
ReportHost_TOOL_LIBS += -lRDLKitUI -lRDLKit -ldispatch

include $(GNUSTEP_MAKEFILES)/tool.make

XVFB = $(if $(DISPLAY),,$(shell command -v xvfb-run >/dev/null 2>&1 && echo xvfb-run -a))

.PHONY: self-test
self-test: all
	LD_LIBRARY_PATH="$(CURDIR)/../../RDLKit/$(GNUSTEP_OBJ_DIR):$(CURDIR)/../../RDLKitUI/$(GNUSTEP_OBJ_DIR):$$LD_LIBRARY_PATH" \
	PATH="$(CURDIR)/../../RDLKit/$(GNUSTEP_OBJ_DIR):$(CURDIR)/../../RDLKitUI/$(GNUSTEP_OBJ_DIR):$$PATH" \
	RDLKITUI_RESOURCES="$(CURDIR)/../../RDLKitUI" \
	  timeout -s ABRT 300 $(XVFB) ./$(GNUSTEP_OBJ_DIR)/ReportHost --self-test Stock.rdl
