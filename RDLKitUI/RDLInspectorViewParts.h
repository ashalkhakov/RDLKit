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

// Model-Builder-style inspector: one compact section per selection kind,
// filled from the model on selection change and applied back field by field.
@interface RDLInspectorView () <NSTextFieldDelegate>
// One declaration per field drives both directions; see RDLInspectorFields.
@property (nonatomic, strong) RDLFieldBindings *bindings;
@property (nonatomic, strong) IBOutlet NSTextField *kindLabel;
@property (nonatomic, strong) IBOutlet NSColorWell *colorWell, *bgColorWell;
@property (nonatomic, strong) IBOutlet NSButton *fontPanelButton;
@property (nonatomic, strong) IBOutlet NSButton *valueExprButton, *fontExprButton;
@property (nonatomic, strong) IBOutlet NSButton *colorExprButton, *formatExprButton, *rectBGExprButton;
// A text box's own background, which the engine paints and the pane did not
// offer; how its text sits in the box; whether it is italic; and what is drawn
// through or under it.
@property (nonatomic, strong) IBOutlet RDLExpressionField *textBGField;
// The four sides of a text box's padding, each its own length or expression.
@property (nonatomic, strong) IBOutlet RDLExpressionField *padLeftField, *padRightField;
@property (nonatomic, strong) IBOutlet RDLExpressionField *padTopField, *padBottomField;
@property (nonatomic, strong) IBOutlet NSButton *padLeftExprButton, *padRightExprButton;
@property (nonatomic, strong) IBOutlet NSButton *padTopExprButton, *padBottomExprButton;
@property (nonatomic, strong) IBOutlet NSButton *textBordersButton, *rectBordersButton;
@property (nonatomic, strong) IBOutlet NSButton *textBGExprButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *verticalPop, *decorationPop;
@property (nonatomic, strong) IBOutlet NSButton *italicCheck;
@property (nonatomic, strong) IBOutlet NSButton *sizeExprButton;
// The column of the selected cell. A column is part of the tablix's body rather
// than an item's property, so it is applied by hand rather than through a key
// path binding -- as are the tablix's row heights.
@property (nonatomic, strong) IBOutlet NSView *cellBox;
@property (nonatomic, strong) IBOutlet NSTextField *cellWidthField;
// Borders for a cell whose contents have no section that offers them: an empty
// cell, or an image, chart or other region in one.
@property (nonatomic, strong) IBOutlet NSButton *cellBordersButton;
// The height of the row the cell is in, whichever row that is.
@property (nonatomic, strong) IBOutlet NSTextField *cellRowHeightField, *cellRowHeightLabel;
// Report section
@property (nonatomic, strong) IBOutlet NSView *docBox;
@property (nonatomic, strong) IBOutlet NSTextField *docNameField, *authorField, *descField;
@property (nonatomic, strong) IBOutlet NSPopUpButton *pagePop;
@property (nonatomic, strong) IBOutlet NSTextField *headerHField, *bodyHField, *footerHField;
// The paper: its size and which way up, its margins and columns, and what the
// pages say before anything names them.
@property (nonatomic, strong) IBOutlet NSView *paperBox;
@property (nonatomic, strong) IBOutlet NSPopUpButton *orientationPop;
@property (nonatomic, strong) IBOutlet NSTextField *pageBGField, *paperWidthField, *paperHeightField;
@property (nonatomic, strong) IBOutlet NSTextField *leftMarginField, *rightMarginField, *topMarginField,
    *bottomMarginField, *columnsField, *columnSpacingField;
@property (nonatomic, strong) IBOutlet RDLExpressionField *initialPageNameField;
@property (nonatomic, strong) IBOutlet NSButton *initialPageNameExprButton, *consumeWhitespaceCheck;
@property (nonatomic, strong) IBOutlet NSTextField *paperWidthLabel, *paperHeightLabel, *leftMarginLabel,
    *rightMarginLabel, *topMarginLabel, *bottomMarginLabel, *columnSpacingLabel;
// Band section
@property (nonatomic, strong) IBOutlet NSView *bandBox;
@property (nonatomic, strong) IBOutlet NSTextField *bandHField, *bandBGField;
// Whether the page header or footer appears on the first and the last page.
@property (nonatomic, strong) IBOutlet NSView *printBox;
@property (nonatomic, strong) IBOutlet NSButton *printOnFirstPageCheck, *printOnLastPageCheck;
// Common item geometry section
@property (nonatomic, strong) IBOutlet NSView *geoBox;
@property (nonatomic, strong) IBOutlet NSTextField *nameField;
// Why the name typed was not taken. Empty the rest of the time.
@property (nonatomic, strong) IBOutlet NSTextField *nameHintLabel;
@property (nonatomic, strong) IBOutlet NSTextField *leftField, *topField, *widthField, *heightField;
// Textbox section
@property (nonatomic, strong) IBOutlet NSView *textBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *valueField, *fontField, *colorField, *formatField;
// Localization: the report's culture, and one text box's override of it.
@property (nonatomic, strong) IBOutlet RDLExpressionField *docLanguageField, *languageField;
// The unit the report is authored in, and the labels that have to say which
// unit their box is in. RDL measurements carry their own unit, so this is a
// matter of what the author reads and types, not of what the file means.
@property (nonatomic, strong) IBOutlet NSPopUpButton *unitPop;
@property (nonatomic, strong) IBOutlet NSTextField *headerHLabel, *bodyHLabel, *footerHLabel,
    *bandHeightLabel, *cellWidthLabel, *tablixHeaderLabel, *tablixRowLabel;
@property (nonatomic, strong) IBOutlet NSButton *docLanguageExprButton, *languageExprButton;
@property (nonatomic, strong) IBOutlet RDLExpressionField *sizeField;
@property (nonatomic, strong) IBOutlet NSPopUpButton *weightPop, *alignPop;
// Line section
@property (nonatomic, strong) IBOutlet NSView *lineBox;
@property (nonatomic, strong) IBOutlet NSTextField *lineColorField;
// A line's own thickness and dash, which the canvas has always drawn and the
// inspector never offered.
@property (nonatomic, strong) IBOutlet RDLExpressionField *lineWidthField;
@property (nonatomic, strong) IBOutlet NSButton *lineWidthExprButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *lineDashPop;
// Rectangle section
@property (nonatomic, strong) IBOutlet NSView *rectBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *rectBGField;
// Image section
@property (nonatomic, strong) IBOutlet NSView *imageBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *imageValueField;
@property (nonatomic, strong) IBOutlet NSButton *imageValueExprButton, *imageImportButton;
@property (nonatomic, strong) IBOutlet NSPopUpButton *imageSourcePop, *imageSizingPop;
// The report's own pictures to show, and what kind a field's bytes are.
@property (nonatomic, strong) IBOutlet NSPopUpButton *imageEmbeddedPop, *imageMimePop;
// The rest of an item's style, in a panel of its own.
@property (nonatomic, strong) IBOutlet NSView *moreStyleBox;
// The report's own pictures, code and variables, each in a panel of its own.
@property (nonatomic, strong) IBOutlet NSButton *embeddedImagesButton, *reportCodeButton, *reportVariablesButton;
// What a subreport shows with no rows, and how it breaks and reads.
@property (nonatomic, strong) IBOutlet RDLExpressionField *subreportNoRowsField;
@property (nonatomic, strong) IBOutlet NSButton *subreportNoRowsExprButton, *subreportOmitBorderCheck;
@property (nonatomic, strong) IBOutlet NSButton *subreportMergeCheck;
// Chart section
@property (nonatomic, strong) IBOutlet NSView *chartBox;
@property (nonatomic, strong) IBOutlet NSPopUpButton *chartDatasetPop, *chartKindPop;
@property (nonatomic, strong) IBOutlet NSButton *chartFiltersButton, *tablixFiltersButton;
@property (nonatomic, strong) IBOutlet NSTextField *titleField, *catField, *valField;
// Subreport section. Which report it shows, and the two things a person does
// with it: pass values to it, and open it -- because its contents belong to
// another file and are edited in that file's own window.
@property (nonatomic, strong) IBOutlet NSView *subreportBox;
@property (nonatomic, strong) IBOutlet NSTextField *subreportNameField, *subreportStatusLabel;
@property (nonatomic, strong) IBOutlet NSButton *subreportEditButton, *subreportParametersButton;
// Tablix section
@property (nonatomic, strong) IBOutlet NSView *tablixBox;
@property (nonatomic, strong) IBOutlet NSView *textStyleBox;
// The rest of a style, which used to be behind the More Style button: every
// one of those settings, in the tab that is for them.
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
// A tablix's own settings: what it shows with no rows, which way its columns
// run, and how its headers behave across pages and when scrolled.
@property (nonatomic, strong) IBOutlet NSView *tablixOptionsBox;
@property (nonatomic, strong) IBOutlet RDLExpressionField *noRowsMessageField;
@property (nonatomic, strong) IBOutlet NSButton *noRowsMessageExprButton;
// A text box's growing and shrinking, and the scope within which a value
// repeated from the row before is hidden.
@property (nonatomic, strong) IBOutlet NSView *textOptionsBox;
@property (nonatomic, strong) IBOutlet NSButton *canGrowCheck, *canShrinkCheck;
@property (nonatomic, strong) IBOutlet NSPopUpButton *hideDuplicatesPop;
// A chart's own settings: how its series combine, its colours, where its title
// and legend go, and what it says with no data.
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
// What every report item has, in the sections that apply to its kind: whether
// it shows and what toggles it; a link (a text box's or an image's); keeping it
// on one page; and the page breaks and page name of a region or rectangle.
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
  // Every section the XIB carries, in the order -buildSections added them.
  // What -stackBoxes: hides before showing the ones that apply.
  NSArray<NSView *> *_sections;
  BOOL _reloading;
  // Set while this inspector is writing a field through the editor. The change
  // comes back as a notification while the write is still on the stack, and
  // filling the fields again from the model then would fight the cursor.
  // Anything else that changes the item -- an undo, another pane, the canvas --
  // arrives with this clear and does reload, which is what makes an undo show.
  BOOL _applying;
  BOOL _completing; // Cocoa re-posts controlTextDidChange: during complete:
}
@end

// What opens a subreport's own file, sent up the responder chain: the
// designer and the designer's window answer it, not the inspector.
@protocol RDLSubreportOpening
- (void)editSubreport:(id)sender;
@end

// What one of its files calls in another.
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
