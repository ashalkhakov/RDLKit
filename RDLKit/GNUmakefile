include $(GNUSTEP_MAKEFILES)/common.make

LIBRARY_NAME = RDLKit
RDLKit_NEEDS_GUI = yes
# gnustep-gui named by the library itself, so that it is loaded first: else
# RDLKit's classes can be there before their superclasses, and libobjc2 crashes
# when another library's +load sends a message (Scripts/installcheck.sh).
RDLKit_LIBRARIES_DEPEND_UPON += -lz -ldispatch $(GUI_LIBS) $(FND_LIBS) $(OBJC_LIBS)
RDLKit_OBJCFLAGS += -fobjc-arc -Wall -Werror=logical-not-parentheses
# Windows DLLs export only what is marked; RDLKIT_EXPORT is dllexport while building.
ifeq ($(OS),Windows_NT)
RDLKit_CPPFLAGS += "-DRDLKIT_EXPORT=__declspec(dllexport) extern"
endif
RDLKit_INCLUDE_DIRS += -IMiniVB
# Every header RDLKit.h imports, as the Xcode framework makes public.
RDLKit_HEADER_FILES = \
  RDLKit.h \
  RDLCompatibility.h \
  RDLReport.h \
  RDLReferenceSites.h \
  RDLParser.h \
  RDLUpgrader.h \
  RDLChartRenderer.h \
  RDLChecker.h \
  RDLZipArchive.h \
  RDLDocxReader.h \
  RDLImporter.h \
  RDLLayoutEngine.h \
  RDLView.h \
  RDLBackend.h \
  RDLGenerator.h \
  RDLJSONPath.h \
  RDLDataProvider.h \
  RDLJSONDataProvider.h \
  RDLXMLDataProvider.h \
  RDLCSVDataProvider.h \
  RDLSubreportLoader.h \
  RDLTextAttributes.h \
  RDLBorderPainter.h \
  RDLLinePainter.h \
  RDLBarcodePattern.h \
  RDLBarcodePainter.h \
  RDLParameterValues.h \
  RDLDataEvaluation.h \
  RDLStringTable.h \
  RDLUnits.h
RDLKit_OBJC_FILES = \
  RDLReport.m \
  RDLReportEnums.m \
  RDLStyle.m \
  RDLTablix.m \
  RDLReportItems.m \
  RDLParser.m \
  RDLWriter.m \
  RDLUpgrader.m \
  RDLUpgraderSupport.m \
  RDLMigration2003.m \
  RDLMigration2005.m \
  RDLMigration2008.m \
  RDLMigration2010.m \
  RDLUpgraderRepairs.m \
  RDLChartRenderer.m \
  RDLChecker.m \
  RDLZipArchive.m \
  RDLDocxReader.m \
  RDLImporter.m \
  MiniVB/RDLExpression.m \
  MiniVB/RDLExpressionCatalog.m \
  RDLLayoutEngine.m \
  RDLLayoutSession.m \
  RDLTextComparer.m \
  RDLLayoutResolving.m \
  RDLLayoutMeasuring.m \
  RDLRowShaping.m \
  RDLTablixExpansion.m \
  RDLChartLayout.m \
  RDLView.m \
  RDLHTMLBackend.m \
  RDLPDFBackend.m \
  RDLDotBitmap.m \
  RDLZPLBackend.m \
  RDLGenerator.m \
  RDLJSONPath.m \
  RDLDataProvider.m \
  RDLJSONDataProvider.m \
  RDLXMLDataProvider.m \
  RDLCSVDataProvider.m \
  RDLSubreportLoader.m \
  RDLTextAttributes.m \
  MiniVB/RDLValueBoxing.m \
  MiniVB/RDLConversions.m \
  MiniVB/RDLReferences.m \
  MiniVB/RDLAggregates.m \
  MiniVB/RDLDateFormats.m \
  MiniVB/RDLVisualBasicText.m \
  MiniVB/RDLVisualBasicDates.m \
  MiniVB/RDLFunctionTable.m \
  MiniVB/RDLDotNetMembers.m \
  MiniVB/RDLForms.m \
  RDLReferenceSites.m \
  MiniVB/RDLCompiler.m \
  MiniVB/RDLVirtualMachine.m \
  RDLBorderPainter.m \
  RDLLinePainter.m \
  RDLBarcodePattern.m \
  RDLBarcodePainter.m \
  RDLMarkup.m \
  MiniVB/RDLCode.m \
  MiniVB/RDLCodeAST.m \
  MiniVB/RDLCodeParser.m \
  MiniVB/RDLExpressionParser.m \
  RDLParameterLayout.m \
  RDLParameterValues.m \
  MiniVB/RDLNumber.m \
  MiniVB/RDLNumberDecimal.m \
  MiniVB/RDLNumberFormat.m \
  RDLDataEvaluation.m \
  RDLStringTable.m \
  RDLReportMaking.m \
  RDLFieldReference.m

# SANITIZE=1: AddressSanitizer; build the app the same way.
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

include $(GNUSTEP_MAKEFILES)/library.make

# Installed flat beside the rest, as the Xcode framework has them and RDLKit.h imports them.
MINIVB_PUBLIC_HEADERS = RDLExpression.h RDLExpressionCatalog.h RDLNumber.h RDLValueBoxing.h

after-install::
	$(ECHO_NOTHING)for file in $(MINIVB_PUBLIC_HEADERS); do \
	  $(INSTALL_DATA) MiniVB/$$file $(GNUSTEP_HEADERS)/RDLKit/$$file; \
	done$(END_ECHO)

after-uninstall::
	$(ECHO_NOTHING)for file in $(MINIVB_PUBLIC_HEADERS); do \
	  rm -f $(GNUSTEP_HEADERS)/RDLKit/$$file; \
	done$(END_ECHO)
