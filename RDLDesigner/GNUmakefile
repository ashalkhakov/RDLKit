include $(GNUSTEP_MAKEFILES)/common.make

APP_NAME = RDLDesigner
RDLDesigner_NEEDS_GUI = yes
RDLDesigner_OBJCFLAGS += -fobjc-arc -Wall -I../RDLKit -I../RDLKit/MiniVB -I../RDLKitUI \
                         -I../RDLKitUI/ThirdParty/DMTabBar -Werror=logical-not-parentheses
RDLDesigner_OBJC_FILES = \
  RDLUpdater-GNUstep.m \
  main.m \
  RDLAppDelegate.m \
  RDLWelcomeWindow.m \
  RDLGeneratorWindow.m \
  RDLNewReport.m \
  RDLNewReportPanel.m
# RDLKit is built beside this and not installed.
ADDITIONAL_LIB_DIRS += -L../RDLKit/$(GNUSTEP_OBJ_DIR) -L../RDLKitUI/$(GNUSTEP_OBJ_DIR)
RDLDesigner_OBJC_LIBS += -lRDLKitUI -lRDLKit -lGSUpdater -ldispatch
RDLDesigner_APPLICATION_ICON = RDLDesigner.png

# Samples is named as a directory: gnustep-make copies resource files flat into
# Resources/, which would separate a subreport from its master and data files.
RDLDesigner_RESOURCE_FILES = \
  Samples

# RDLKitUI's XIBs too, for running from the tree (RDLKitUIBundle()).
RDLDesigner_RESOURCE_FILES += \
  RDLDesigner.png \
  MainMenu.xib \
  RDLWelcomeWindow.xib \
  RDLGeneratorWindow.xib \
  RDLNewReportPanel.xib \
  ../RDLKitUI/RDLAddElementPanel.xib \
  ../RDLKitUI/RDLBordersEditor.xib \
  ../RDLKitUI/RDLChartAxisEditor.xib \
  ../RDLKitUI/RDLChartSeriesEditor.xib \
  ../RDLKitUI/RDLCodeEditor.xib \
  ../RDLKitUI/RDLDataSourceNavigator.xib \
  ../RDLKitUI/RDLDataSourceView.xib \
  ../RDLKitUI/RDLDatasetFieldsView.xib \
  ../RDLKitUI/RDLDatasetNavigator.xib \
  ../RDLKitUI/RDLDatasetOptionsEditor.xib \
  ../RDLKitUI/RDLEmbeddedImagesEditor.xib \
  ../RDLKitUI/RDLExpressionEditor.xib \
  ../RDLKitUI/RDLFieldInspectorView.xib \
  ../RDLKitUI/RDLFilterEditor.xib \
  ../RDLKitUI/RDLGroupPropertiesEditor.xib \
  ../RDLKitUI/RDLGroupsView.xib \
  ../RDLKitUI/RDLParameterLayoutPane.xib \
  ../RDLKitUI/RDLReportDesignerCommands.xib \
  ../RDLKitUI/RDLDataView.xib \
  ../RDLKitUI/RDLCanvasMenus.xib \
  ../RDLKitUI/RDLInsertPalette.xib \
  ../RDLKitUI/RDLInspectorSections.xib \
  ../RDLKitUI/RDLParameterInspectorView.xib \
  ../RDLKitUI/RDLParameterNavigator.xib \
  ../RDLKitUI/RDLPreviewWindow.xib \
  ../RDLKitUI/RDLProblemsView.xib \
  ../RDLKitUI/RDLRenderInputsEditor.xib \
  ../RDLKitUI/RDLReportDesigner.xib \
  ../RDLKitUI/RDLReportDesignerWindow.xib \
  ../RDLKitUI/RDLReportViewController.xib \
  ../RDLKitUI/RDLReportViewerWindow.xib \
  ../RDLKitUI/RDLRichTextEditor.xib \
  ../RDLKitUI/RDLSortEditor.xib \
  ../RDLKitUI/RDLSourceView.xib \
  ../RDLKitUI/RDLStylePanel.xib \
  ../RDLKitUI/RDLSubreportParametersEditor.xib \
  ../RDLKitUI/RDLValueListEditor.xib \
  ../RDLKitUI/RDLVariablesEditor.xib

# Empty: -[RDLAppDelegate loadMenuBar] loads the menu bar so the Samples submenu gets a real outlet.
RDLDesigner_MAIN_MODEL_FILE =

# SANITIZE=1: AddressSanitizer; build RDLKit the same way.
ifeq ($(SANITIZE),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=address -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=address
endif

# UBSAN=1: undefined-behaviour sanitizer.
ifeq ($(UBSAN),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=undefined -fno-omit-frame-pointer -g
ADDITIONAL_CFLAGS += -fsanitize=undefined -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=undefined
endif

include $(GNUSTEP_MAKEFILES)/application.make
