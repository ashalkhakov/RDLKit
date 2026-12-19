# The designer's UI tests, a bundle RDLDesigner loads and runs (needs tools-xctest).
# RDL_UI_TESTS=Class[.method][,...] picks some; RDL_UI_ARTIFACTS is where screenshots go.
include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = RDLDesignerUITests
RDLDesignerUITests_STANDARD_INSTALL = no
RDLDesignerUITests_PRINCIPAL_CLASS = RDLUIHost

RDLDesignerUITests_OBJC_FILES = \
  RDLUIHost.m \
  RDLUIDriver.m \
  RDLUITestCase.m \
  RDLUIDocumentTests.m \
  RDLUICanvasTests.m \
  RDLUITablixTests.m \
  RDLUIDataTests.m \
  RDLUIWindowTests.m
RDLDesignerUITests_OBJCFLAGS += -fobjc-arc -Wall -Werror=logical-not-parentheses
RDLDesignerUITests_INCLUDE_DIRS = -I../RDLKit -I../RDLKit/MiniVB -I../RDLKitUI -I../RDLDesigner \
                                  -I../RDLKitUI/ThirdParty/DMTabBar
# A Windows DLL must name every library it uses, unlike an ELF bundle.
ADDITIONAL_LIB_DIRS += -L../RDLKit/$(GNUSTEP_OBJ_DIR) -L../RDLKitUI/$(GNUSTEP_OBJ_DIR)
RDLDesignerUITests_BUNDLE_LIBS += -lRDLKitUI -lRDLKit -lXCTest -ldispatch
RDLDesignerUITests_NEEDS_GUI = yes

include $(GNUSTEP_MAKEFILES)/bundle.make

XVFB = $(if $(DISPLAY),,$(shell command -v xvfb-run >/dev/null 2>&1 && echo xvfb-run -a -s \"-screen 0 1600x1200x24\"))
RDL_UI_ARTIFACTS ?= $(CURDIR)/$(GNUSTEP_OBJ_DIR)/artifacts
TEST_TIMEOUT ?= 900

.PHONY: run-tests
# A home of its own keeps the app's defaults apart from the user's.
run-tests: all
	$(MAKE) -C ../RDLDesigner
	rm -rf "$(RDL_UI_ARTIFACTS)" "$(CURDIR)/$(GNUSTEP_OBJ_DIR)/home"
	mkdir -p "$(RDL_UI_ARTIFACTS)" "$(CURDIR)/$(GNUSTEP_OBJ_DIR)/home"
	HOME="$(CURDIR)/$(GNUSTEP_OBJ_DIR)/home" \
	RDL_UI_ARTIFACTS="$(RDL_UI_ARTIFACTS)" \
	LD_LIBRARY_PATH="$(CURDIR)/../RDLKit/$(GNUSTEP_OBJ_DIR):$(CURDIR)/../RDLKitUI/$(GNUSTEP_OBJ_DIR):$$LD_LIBRARY_PATH" \
	PATH="$(CURDIR)/../RDLKit/$(GNUSTEP_OBJ_DIR):$(CURDIR)/../RDLKitUI/$(GNUSTEP_OBJ_DIR):$$PATH" \
	  timeout -s ABRT $(TEST_TIMEOUT) $(XVFB) ../RDLDesigner/RDLDesigner.app/RDLDesigner \
	    -GSAppKitUserBundles '("$(CURDIR)/$(BUNDLE_NAME).bundle")'
