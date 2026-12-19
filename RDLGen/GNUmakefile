include $(GNUSTEP_MAKEFILES)/common.make

TOOL_NAME = rdlgen
rdlgen_OBJCFLAGS += -fobjc-arc -I../RDLKit -I../RDLKit/MiniVB -Werror=logical-not-parentheses
rdlgen_OBJC_FILES = main.m
# RDLKit is built beside this and not installed.
ADDITIONAL_LIB_DIRS += -L../RDLKit/$(GNUSTEP_OBJ_DIR)
rdlgen_TOOL_LIBS += -lRDLKit -ldispatch
rdlgen_NEEDS_GUI = yes

include $(GNUSTEP_MAKEFILES)/tool.make
