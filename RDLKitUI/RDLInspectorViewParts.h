/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What RDLInspectorView's files share with each other and no one else.
#import "RDLInspectorView.h"
#import "RDLKitUIBundle.h"
#import "RDLBordersEditor.h"
#import "RDLTablixStructure.h"
#import "RDLChange.h"
#import "RDLEditor.h"
#import "RDLItemFactory.h"
#import "RDLSelection.h"
#import "RDLEditingContext.h"
#import "RDLKit.h"
#import "RDLToolbarIcons.h"
#import "RDLFilterEditor.h"
#import "RDLSortEditor.h"
#import "RDLChartAxisEditor.h"
#import "RDLChartSeriesEditor.h"
#import "RDLValueListEditor.h"
#import "RDLEmbeddedImages.h"
#import "RDLEmbeddedImagesEditor.h"
#import "RDLCodeEditor.h"
#import "RDLVariablesEditor.h"
#import "RDLStylePanel.h"
#import "RDLSubreportParametersEditor.h"
#import "RDLExpressionHelper.h"
#import "RDLInspectorFields.h"
#import "RDLRichTextCodec.h"
#import "RDLExpressionField.h"
#import "RDLExpressionEditor.h"
#import "RDLRichTextEditor.h"
#import "RDLTextAttributes.h"

@interface RDLInspectorView () <NSTextFieldDelegate>
@property (nonatomic, strong) RDLFieldBindings *bindings;
@property (nonatomic, strong) IBOutlet NSTextField *kindLabel;
@property (nonatomic, strong) IBOutlet NSColorWell *colorWell, *bgColorWell;
@property (nonatomic, strong) IBOutlet NSButton *fontPanelButton;
@property (nonatomic, strong) IBOutlet NSButton *valueExprButton, *fontExprButton;
@property (nonatomic, strong) IBOutlet NSButton *colorExprButton, *formatExprButton, *rectBGExprButton;
@property (nonatomic, strong) IBOutlet RDLExpressionField *textBGField;
@property (nonatomic, strong) IBOutlet RDLExpressionField *padLeftField, *padRightField;
@property (nonatomic, strong) IBOutlet RDLExpressionField *padTopField, *padBottomField;
@property (nonatomic, strong) IBOutlet NSButton *padLeftExprButton, *padRightExprButton;
@property (nonatomic, strong) IBOutlet NSButton *padTopExprButton, *padBottomExprButton;
@property (nonatomic, strong) IBOutlet NSButton *textBordersButton, *rectBordersButton;
@property (nonatomic, strong) IBOutlet NSButton *textBGExprButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *verticalPop, *decorationPop;
@property (nonatomic, strong) IBOutlet NSButton *italicCheck;
@property (nonatomic, strong) IBOutlet NSButton *sizeExprButton;
// Column width and row heights are body properties, applied by hand rather than by key-path binding.
@property (nonatomic, strong) IBOutlet NSView *cellBox;
@property (nonatomic, strong) IBOutlet NSTextField *cellWidthField;
// For a cell whose contents have no section offering borders.
@property (nonatomic, strong) IBOutlet NSButton *cellBordersButton;
@property (nonatomic, strong) IBOutlet NSTextField *cellRowHeightField, *cellRowHeightLabel;
@property (nonatomic, strong) IBOutlet NSView *docBox;
@property (nonatomic, strong) IBOutlet NSTextField *docNameField, *authorField, *descField;
@property (nonatomic, strong) IBOutlet NSPopUpButton *pagePop;
@property (nonatomic, strong) IBOutlet NSTextField *headerHField, *bodyHField, *footerHField;
@property (nonatomic, strong) IBOutlet NSView *paperBox;
@property (nonatomic, strong) IBOutlet NSPopUpButton *orientationPop;
@property (nonatomic, strong) IBOutlet NSTextField *pageBGField, *paperWidthField, *paperHeightField;
@property (nonatomic, strong) IBOutlet NSTextField *leftMarginField, *rightMarginField, *topMarginField,
    *bottomMarginField, *columnsField, *columnSpacingField;
@property (nonatomic, strong) IBOutlet RDLExpressionField *initialPageNameField;
@property (nonatomic, strong) IBOutlet NSButton *initialPageNameExprButton, *consumeWhitespaceCheck;
@property (nonatomic, strong) IBOutlet NSTextField *paperWidthLabel, *paperHeightLabel, *leftMarginLabel,
    *rightMarginLabel, *topMarginLabel, *bottomMarginLabel, *columnSpacingLabel;
@property (nonatomic, strong) IBOutlet NSView *bandBox;
@property (nonatomic, strong) IBOutlet NSTextField *bandHField, *bandBGField;
@property (nonatomic, strong) IBOutlet NSView *printBox;
@property (nonatomic, strong) IBOutlet NSButton *printOnFirstPageCheck, *printOnLastPageCheck;
@property (nonatomic, strong) IBOutlet NSView *geoBox;
@property (nonatomic, strong) IBOutlet NSTextField *nameField;
// Empty unless the typed name was refused.
@property (nonatomic, strong) IBOutlet NSTextField *nameHintLabel;
@property (nonatomic, strong) IBOutlet NSTextField *leftField, *topField, *widthField, *heightField;
@property (nonatomic, strong) IBOutlet NSView *textBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *valueField, *fontField, *colorField, *formatField;
@property (nonatomic, strong) IBOutlet RDLExpressionField *docLanguageField, *languageField;
// Display unit only; RDL measurements carry their own unit.
@property (nonatomic, strong) IBOutlet NSPopUpButton *unitPop;
@property (nonatomic, strong) IBOutlet NSTextField *headerHLabel, *bodyHLabel, *footerHLabel,
    *bandHeightLabel, *cellWidthLabel, *tablixHeaderLabel, *tablixRowLabel;
@property (nonatomic, strong) IBOutlet NSButton *docLanguageExprButton, *languageExprButton;
@property (nonatomic, strong) IBOutlet RDLExpressionField *sizeField;
@property (nonatomic, strong) IBOutlet NSPopUpButton *weightPop, *alignPop;
@property (nonatomic, strong) IBOutlet NSView *lineBox;
@property (nonatomic, strong) IBOutlet NSTextField *lineColorField;
@property (nonatomic, strong) IBOutlet RDLExpressionField *lineWidthField;
@property (nonatomic, strong) IBOutlet NSButton *lineWidthExprButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *lineDashPop;
@property (nonatomic, strong) IBOutlet NSView *rectBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *rectBGField;
@property (nonatomic, strong) IBOutlet NSView *codeBox;
@property (nonatomic, strong) IBOutlet NSPopUpButton *codeSymbologyPop;
@property (nonatomic, strong) IBOutlet RDLExpressionField *codeValueField, *codeResolutionField;
@property (nonatomic, strong) IBOutlet NSButton *codeValueExprButton, *codeResolutionExprButton;
@property (nonatomic, strong) IBOutlet NSView *imageBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *imageValueField;
@property (nonatomic, strong) IBOutlet NSButton *imageValueExprButton, *imageImportButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *imageSourcePop, *imageSizingPop;
@property (nonatomic, strong) IBOutlet NSPopUpButton *imageEmbeddedPop, *imageMimePop;
@property (nonatomic, strong) IBOutlet NSView *moreStyleBox;
@property (nonatomic, strong) IBOutlet NSButton *embeddedImagesButton, *reportCodeButton, *reportVariablesButton;
@property (nonatomic, strong) IBOutlet RDLExpressionField *subreportNoRowsField;
@property (nonatomic, strong) IBOutlet NSButton *subreportNoRowsExprButton, *subreportOmitBorderCheck;
@property (nonatomic, strong) IBOutlet NSButton *subreportMergeCheck;
@property (nonatomic, strong) IBOutlet NSView *chartBox;
@property (nonatomic, strong) IBOutlet NSPopUpButton *chartDatasetPop, *chartKindPop;
@property (nonatomic, strong) IBOutlet NSButton *chartFiltersButton, *tablixFiltersButton;
@property (nonatomic, strong) IBOutlet NSTextField *titleField, *catField, *valField;
@property (nonatomic, strong) IBOutlet NSView *subreportBox;
@property (nonatomic, strong) IBOutlet NSTextField *subreportNameField, *subreportStatusLabel;
@property (nonatomic, strong) IBOutlet NSButton *subreportEditButton, *subreportParametersButton;
@property (nonatomic, strong) IBOutlet NSView *tablixBox;
@property (nonatomic, strong) IBOutlet NSView *textStyleBox;
@property (nonatomic, strong) IBOutlet NSView *styleRestBox;
@property (nonatomic, strong) IBOutlet NSTextField *styleLineHeightField, *styleShadowOffsetField;
@property (nonatomic, strong) IBOutlet NSTextField *styleShadowColorField, *styleNumeralLanguageField;
@property (nonatomic, strong) IBOutlet NSTextField *styleGradientEndField;
@property (nonatomic, strong) IBOutlet NSColorWell *styleShadowColorWell, *styleGradientEndWell;
@property (nonatomic, strong) IBOutlet NSPopUpButton *styleWritingModePop, *styleDirectionPop;
@property (nonatomic, strong) IBOutlet NSPopUpButton *styleBidiPop, *styleTextEffectPop;
@property (nonatomic, strong) IBOutlet NSPopUpButton *styleCalendarPop, *styleNumeralVariantPop;
@property (nonatomic, strong) IBOutlet NSPopUpButton *styleGradientPop;
@property (nonatomic, strong) IBOutlet NSButton *styleImageButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *tablixDatasetPop;
@property (nonatomic, strong) IBOutlet NSTextField *tablixHeaderHField, *tablixRowHField;
@property (nonatomic, strong) IBOutlet NSView *tablixOptionsBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *noRowsMessageField;
@property (nonatomic, strong) IBOutlet NSButton *noRowsMessageExprButton;
@property (nonatomic, strong) IBOutlet NSView *textOptionsBox;
@property (nonatomic, strong) IBOutlet NSButton *canGrowCheck, *canShrinkCheck;
@property (nonatomic, strong) IBOutlet NSPopUpButton *hideDuplicatesPop;
@property (nonatomic, strong) IBOutlet NSView *chartOptionsBox;
@property (nonatomic, strong) IBOutlet NSPopUpButton *chartSubtypePop, *chartPalettePop, *chartTitlePositionPop;
@property (nonatomic, strong) IBOutlet NSButton *showLegendCheck;
@property (nonatomic, strong) IBOutlet NSPopUpButton *legendPositionPop, *legendLayoutPop;
@property (nonatomic, strong) IBOutlet RDLExpressionField *noDataMessageField;
@property (nonatomic, strong) IBOutlet NSButton *noDataMessageExprButton, *chartAxesButton;
@property (nonatomic, strong) IBOutlet NSButton *chartSeriesButton, *customColorsButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *layoutDirectionPop;
@property (nonatomic, strong) IBOutlet NSTextField *groupsBeforeRowHeadersField;
@property (nonatomic, strong) IBOutlet NSButton *tablixSortingButton;
@property (nonatomic, strong) IBOutlet NSButton *repeatColumnHeadersCheck, *repeatRowHeadersCheck,
    *fixedColumnHeadersCheck, *fixedRowHeadersCheck, *omitBorderCheck;
@property (nonatomic, strong) IBOutlet NSView *nameBox, *visibilityBox, *linkBox, *keepBox, *pageBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *hiddenField, *hyperlinkField;
@property (nonatomic, strong) IBOutlet RDLExpressionField *pageBreakDisabledField, *pageNameField;
@property (nonatomic, strong) IBOutlet NSButton *hiddenExprButton, *hyperlinkExprButton;
@property (nonatomic, strong) IBOutlet NSButton *pageBreakDisabledExprButton, *pageNameExprButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *toggleItemPop, *pageBreakPop;
@property (nonatomic, strong) IBOutlet NSButton *keepTogetherCheck, *resetPageNumberCheck;
@end

@interface RDLInspectorView () {
@package
  // In -buildSections order; -stackBoxes: hides all before showing those that apply.
  NSArray<NSView *> *_sections;
  BOOL _reloading;
  // Set while writing through the editor, so the echoed change notification doesn't reload fields under the cursor.
  BOOL _applying;
  BOOL _completing; // Cocoa re-posts controlTextDidChange: during complete:
}
@end

// Sent up the responder chain; the designer and its window answer it.
@protocol RDLSubreportOpening
- (void)editSubreport:(id)sender;
@end

@interface RDLInspectorView (RDLParts)
- (void)syncSortingButton:(NSButton *)button count:(NSUInteger)count;
- (void)syncFiltersButton:(NSButton *)button count:(NSUInteger)count;
- (void)fillSubreportStatus:(RDLSubreport *)sub;
- (void)declareRestOfStyle;
- (void)declareBindings;
- (void)sayAboutTheName:(NSString *)why;
- (BOOL)applyHideDuplicatesControl:(id)sender item:(RDLItem *)it;
- (BOOL)applyEmbeddedImageControl:(id)sender item:(RDLItem *)it;
- (BOOL)applyToggleControl:(id)sender item:(RDLItem *)it;
- (NSString *)stringFromInches:(CGFloat)inches;
- (BOOL)applyRowHeightControl:(id)sender;
- (BOOL)applyCellControl:(id)sender;
- (void)syncDependentControls;
- (void)fillPaper:(RDLPage *)page;
- (BOOL)applyPaperControl:(id)sender;
- (void)applyExpressionContexts;
- (void)showCellBorders:(BOOL)shown;
@end
