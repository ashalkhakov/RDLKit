# The designer's XCTest bundle (needs tools-xctest); `make run-tests` runs it.
include $(GNUSTEP_MAKEFILES)/common.make

BUNDLE_NAME = RDLDesignerTests
RDLDesignerTests_STANDARD_INSTALL = no

# The app's sources compiled in, all but main.m, whose main() would collide with the runner's.
RDLDesignerTests_OBJC_FILES = \
  ../RDLDesigner/RDLUpdater.m \
  RDLEditingCoreTests.m \
  RDLCanvasTests.m \
  RDLDesignerTestSupport.m \
  RDLWindowTests.m \
  RDLPortabilityTests.m \
  RDLRoundTripTests.m \
  RDLInspectorTests.m \
  RDLExpressionUITests.m \
  RDLRichTextTests.m \
  RDLTablixUITests.m \
  RDLNewReportTests.m \
  ../RDLKitUI/RDLChange.m \
  ../RDLKitUI/RDLDocument.m \
  ../RDLKitUI/RDLEditingContext.m \
  ../RDLKitUI/RDLEditor.m \
  ../RDLKitUI/RDLEditorData.m \
  ../RDLKitUI/RDLEditorArrange.m \
  ../RDLKitUI/RDLEditorStructure.m \
  ../RDLKitUI/RDLTablixStructure.m \
  ../RDLKitUI/RDLExpressionHelper.m \
  ../RDLKitUI/RDLInspectorFields.m \
  ../RDLKitUI/RDLItemFactory.m \
  ../RDLDesigner/RDLNewReport.m \
  ../RDLDesigner/RDLNewReportPanel.m \
  ../RDLKitUI/RDLPageGeometry.m \
  ../RDLKitUI/RDLRichTextCodec.m \
  ../RDLKitUI/RDLPlainTextEdit.m \
  ../RDLKitUI/RDLRichTextFormatter.m \
  ../RDLKitUI/RDLSamples.m \
  ../RDLKitUI/RDLSelection.m \
  ../RDLKitUI/RDLRichTextEditor.m \
  ../RDLKitUI/RDLExpressionEditor.m \
  ../RDLKitUI/RDLInsertPalette.m \
  ../RDLKitUI/RDLExpressionCell.m \
  ../RDLKitUI/RDLExpressionField.m \
  ../RDLKitUI/RDLFilterEditor.m \
  ../RDLKitUI/RDLSortEditor.m \
  ../RDLKitUI/RDLValueListEditor.m \
  ../RDLKitUI/RDLEmbeddedImages.m \
  ../RDLKitUI/RDLEmbeddedImagesEditor.m \
  ../RDLKitUI/RDLDatasetOptionsEditor.m \
  ../RDLKitUI/RDLVariablesEditor.m \
  ../RDLKitUI/RDLCodeEditor.m \
  ../RDLKitUI/RDLStylePanel.m \
  ../RDLKitUI/RDLPreviewWindow.m \
  ../RDLKitUI/RDLGroupsView.m \
  ../RDLKitUI/RDLParameterGridView.m \
  ../RDLKitUI/RDLParameterLayoutPane.m \
  ../RDLKitUI/RDLProblemsView.m \
  ../RDLKitUI/RDLSourceView.m \
  ../RDLKitUI/RDLSnapGuides.m \
  ../RDLKitUI/RDLChartAxisEditor.m \
  ../RDLKitUI/RDLChartSeriesEditor.m \
  ../RDLKitUI/RDLGroupPropertiesEditor.m \
  ../RDLKitUI/RDLToolbarIcons.m \
  ../RDLKitUI/RDLPane.m \
  ../RDLKitUI/RDLMenuTemplates.m \
  ../RDLKitUI/RDLExpressionTheme.m \
  ../RDLKitUI/RDLExpressionTextStorage.m \
  ../RDLKitUI/RDLDatasetNavigator.m \
  ../RDLKitUI/RDLReportDesigner.m \
  ../RDLKitUI/RDLReportDesignerSplit.m \
  ../RDLKitUI/RDLReportDesignerElements.m \
  ../RDLKitUI/RDLReportDesignerPanes.m \
  ../RDLKitUI/RDLReportDesignerWindowController.m \
  ../RDLKitUI/RDLReportViewController.m \
  ../RDLKitUI/RDLReportViewerWindowController.m \
  ../RDLKitUI/RDLKitUIBundle.m \
  RDLEmbeddingTests.m \
  ../RDLKitUI/RDLCanvasView.m \
  ../RDLKitUI/RDLCanvasRenderer.m \
  ../RDLKitUI/RDLCanvasInteraction.m \
  ../RDLKitUI/RDLInPlaceEditor.m \
  ../RDLKitUI/RDLInspectorView.m \
  ../RDLKitUI/RDLInspectorBindings.m \
  ../RDLKitUI/RDLInspectorFill.m \
  ../RDLKitUI/RDLInspectorApply.m \
  ../RDLKitUI/RDLInspectorPaper.m \
  ../RDLKitUI/RDLDataView.m \
  ../RDLKitUI/RDLParameterPrompts.m \
  ../RDLKitUI/RDLRenderInputsEditor.m \
  ../RDLKitUI/RDLOutlineDataSource.m \
  ../RDLKitUI/RDLOutlineView.m \
  ../RDLKitUI/RDLTabBadge.m \
  ../RDLKitUI/ThirdParty/DMTabBar/DMTabBar.m \
  ../RDLKitUI/ThirdParty/DMTabBar/DMTabBarItem.m \
  ../RDLKitUI/RDLFieldInspectorView.m \
  ../RDLKitUI/RDLDatasetFieldsView.m \
  ../RDLDesigner/RDLGeneratorWindow.m \
  ../RDLKitUI/RDLParameterNavigator.m \
  ../RDLKitUI/RDLDataSourceNavigator.m \
  ../RDLKitUI/RDLDataSourceView.m \
  ../RDLKitUI/RDLParameterInspectorView.m \
  ../RDLKitUI/RDLBordersEditor.m \
  ../RDLKitUI/RDLSubreportParametersEditor.m \
  ../RDLDesigner/RDLAppDelegate.m \
  ../RDLDesigner/RDLWelcomeWindow.m
RDLDesignerTests_OBJCFLAGS += -fobjc-arc -Wall -Werror=logical-not-parentheses
# Xcode resolves "DMTabBar.h" through its header map; gnustep-make needs the path.
RDLDesignerTests_INCLUDE_DIRS = -I../RDLKit -I../RDLKit/MiniVB -I../RDLKitUI -I../RDLDesigner \
                                -I../RDLKitUI/ThirdParty/DMTabBar
ADDITIONAL_LIB_DIRS += -L../RDLKit/$(GNUSTEP_OBJ_DIR)
RDLDesignerTests_BUNDLE_LIBS += -lRDLKit -lXCTest -ldispatch
RDLDesignerTests_NEEDS_GUI = yes

# Panels are looked up with -bundleForClass:, which resolves to this bundle.
RDLDesignerTests_RESOURCE_FILES = \
  ../RDLKitUI/RDLReportDesigner.xib \
  ../RDLKitUI/RDLReportDesignerWindow.xib \
  ../RDLKitUI/RDLReportViewController.xib \
  ../RDLKitUI/RDLReportViewerWindow.xib \
  ../RDLKitUI/RDLInspectorSections.xib \
  ../RDLKitUI/RDLFilterEditor.xib \
  ../RDLKitUI/RDLSortEditor.xib \
  ../RDLKitUI/RDLValueListEditor.xib \
  ../RDLKitUI/RDLEmbeddedImagesEditor.xib \
  ../RDLKitUI/RDLDatasetOptionsEditor.xib \
  ../RDLKitUI/RDLVariablesEditor.xib \
  ../RDLKitUI/RDLCodeEditor.xib \
  ../RDLKitUI/RDLStylePanel.xib \
  ../RDLKitUI/RDLPreviewWindow.xib \
  ../RDLKitUI/RDLGroupsView.xib \
  ../RDLKitUI/RDLParameterLayoutPane.xib \
  ../RDLKitUI/RDLReportDesignerCommands.xib \
  ../RDLKitUI/RDLDataView.xib \
  ../RDLKitUI/RDLCanvasMenus.xib \
  ../RDLKitUI/RDLProblemsView.xib \
  ../RDLKitUI/RDLSourceView.xib \
  ../RDLKitUI/RDLChartAxisEditor.xib \
  ../RDLKitUI/RDLChartSeriesEditor.xib \
  ../RDLKitUI/RDLGroupPropertiesEditor.xib \
  ../RDLKitUI/RDLBordersEditor.xib \
  ../RDLKitUI/RDLDatasetNavigator.xib \
  ../RDLKitUI/RDLInsertPalette.xib \
  ../RDLKitUI/RDLDatasetFieldsView.xib \
  ../RDLKitUI/RDLFieldInspectorView.xib \
  ../RDLKitUI/RDLExpressionEditor.xib \
  ../RDLKitUI/RDLRichTextEditor.xib \
  ../RDLDesigner/RDLNewReportPanel.xib \
  ../RDLKitUI/RDLDataSourceNavigator.xib \
  ../RDLKitUI/RDLParameterNavigator.xib \
  ../RDLKitUI/RDLParameterInspectorView.xib \
  ../RDLKitUI/RDLDataSourceView.xib \
  ../RDLKitUI/RDLSubreportParametersEditor.xib \
  ../RDLKitUI/RDLRenderInputsEditor.xib \
  ../RDLDesigner/RDLGeneratorWindow.xib \
  ../RDLDesigner/RDLWelcomeWindow.xib \
  ../RDLKitUI/RDLAddElementPanel.xib \
  ../RDLDesigner/MainMenu.xib \
  ../RDLDesigner/Samples

# SANITIZE=1: AddressSanitizer.
ifeq ($(SANITIZE),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=address -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=address
# xctest is not instrumented, so the ASan runtime is preloaded; its name depends on the architecture.
ASAN_ARCH := $(shell uname -m)
ASAN_LIB := $(shell $(CC) -print-file-name=libclang_rt.asan-$(ASAN_ARCH).so)
# handle_abort=1 symbolizes the timeout's SIGABRT.
SANITIZE_ENV := LD_PRELOAD="$(ASAN_LIB)" ASAN_OPTIONS=detect_leaks=0:abort_on_error=1:handle_abort=1
endif

# UBSAN=1: undefined-behaviour sanitizer.
ifeq ($(UBSAN),1)
ADDITIONAL_OBJCFLAGS += -fsanitize=undefined -fno-omit-frame-pointer -g
ADDITIONAL_CFLAGS += -fsanitize=undefined -fno-omit-frame-pointer -g
ADDITIONAL_LDFLAGS += -fsanitize=undefined
# Preloaded for the same reason as ASan; halt_on_error=0 reports everything in one run.
UBSAN_ARCH := $(shell uname -m)
UBSAN_LIB := $(shell $(CC) -print-file-name=libclang_rt.ubsan_standalone-$(UBSAN_ARCH).so)
SANITIZE_ENV := LD_PRELOAD="$(UBSAN_LIB)" UBSAN_OPTIONS=print_stacktrace=1:halt_on_error=0
endif

include $(GNUSTEP_MAKEFILES)/bundle.make

XCTEST ?= xctest

.PHONY: run-tests
# A modal panel can wait forever with no window manager; the abort's backtrace shows where.
TEST_TIMEOUT ?= 600

run-tests: all
	$(SANITIZE_ENV) \
	LD_LIBRARY_PATH="$(CURDIR)/../RDLKit/$(GNUSTEP_OBJ_DIR):$$LD_LIBRARY_PATH" \
	PATH="$(CURDIR)/../RDLKit/$(GNUSTEP_OBJ_DIR):$$PATH" \
	  timeout -s ABRT $(TEST_TIMEOUT) $(XCTEST) $(BUNDLE_NAME).bundle
