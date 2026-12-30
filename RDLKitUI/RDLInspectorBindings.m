/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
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
#import "RDLInspectorViewParts.h"

// The delegate methods the class says it answers are answered here.
#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLInspectorView (RDLBindings)

#pragma mark - Field bindings

// Composite fields (value, margins, page popup, band background) stay in -changed: so each undoes as one step.
static void RDLFillStyleChoices(NSPopUpButton *pop, NSInteger first, NSInteger last,
                                NSString *(^name)(NSInteger)) {
  [pop removeAllItems];
  [pop addItemWithTitle:@"Not set"];
  for (NSInteger value = first; value <= last; value++)
    [[pop menu] addItemWithTitle:name(value) ?: @"" action:NULL keyEquivalent:@""];
}

- (void)declareRestOfStyle {
  RDLFillStyleChoices(self.styleWritingModePop, RDLWritingModeHorizontal, RDLWritingModeRotate270,
                      ^NSString *(NSInteger v) {
                        return RDLWordsOfName(RDLStringFromWritingMode((RDLWritingMode)v));
                      });
  RDLFillStyleChoices(self.styleDirectionPop, RDLLayoutDirectionLTR, RDLLayoutDirectionRTL,
                      ^NSString *(NSInteger v) {
                        return v == RDLLayoutDirectionRTL ? @"Right to left" : @"Left to right";
                      });
  RDLFillStyleChoices(self.styleBidiPop, RDLUnicodeBiDiNormal, RDLUnicodeBiDiBiDiOverride,
                      ^NSString *(NSInteger v) {
                        return RDLWordsOfName(RDLStringFromUnicodeBiDi((RDLUnicodeBiDi)v));
                      });
  RDLFillStyleChoices(self.styleTextEffectPop, RDLTextEffectNone, RDLTextEffectFrame,
                      ^NSString *(NSInteger v) {
                        return RDLWordsOfName(RDLStringFromTextEffect((RDLTextEffect)v));
                      });
  RDLFillStyleChoices(self.styleCalendarPop, RDLCalendarDefault, RDLCalendarThaiBuddhist,
                      ^NSString *(NSInteger v) {
                        return RDLWordsOfName(RDLStringFromCalendar((RDLCalendar)v));
                      });
  RDLFillStyleChoices(self.styleNumeralVariantPop, 1, 7, ^NSString *(NSInteger v) {
    return [NSString stringWithFormat:@"%ld", (long)v];
  });
  RDLFillStyleChoices(self.styleGradientPop, RDLGradientTypeNone, RDLGradientTypeVerticalCenter,
                      ^NSString *(NSInteger v) {
                        return RDLWordsOfName(RDLStringFromGradientType((RDLGradientType)v));
                      });

  NSArray<NSArray *> *choices = @[
    @[ self.styleWritingModePop, @"style.writingMode", @(RDLWritingModeHorizontal), @(RDLWritingModeRotate270) ],
    @[ self.styleDirectionPop, @"style.direction", @(RDLLayoutDirectionLTR), @(RDLLayoutDirectionRTL) ],
    @[ self.styleBidiPop, @"style.unicodeBiDi", @(RDLUnicodeBiDiNormal), @(RDLUnicodeBiDiBiDiOverride) ],
    @[ self.styleTextEffectPop, @"style.textEffect", @(RDLTextEffectNone), @(RDLTextEffectFrame) ],
    @[ self.styleCalendarPop, @"style.calendar", @(RDLCalendarDefault), @(RDLCalendarThaiBuddhist) ],
    @[ self.styleNumeralVariantPop, @"style.numeralVariant", @1, @7 ],
    @[ self.styleGradientPop, @"style.backgroundGradientType", @(RDLGradientTypeNone), @(RDLGradientTypeVerticalCenter) ],
  ];
  for (NSArray *choice in choices) {
    NSMutableArray *values = [NSMutableArray arrayWithObject:[NSNull null]];
    for (NSInteger v = [choice[2] integerValue]; v <= [choice[3] integerValue]; v++)
      [values addObject:@(v)];
    [self.bindings bind:choice[0]
            keyPath:choice[1]
              scope:RDLFieldScopeItem
               kind:RDLFieldKindPopUpIndex
             values:values
        placeholder:nil];
  }
  [self.bindings bind:self.styleLineHeightField keyPath:@"style.lineHeight" scope:RDLFieldScopeItem
             kind:RDLFieldKindLengthOrExpression];
  [self.bindings bind:self.styleShadowOffsetField keyPath:@"style.shadowOffset" scope:RDLFieldScopeItem
             kind:RDLFieldKindLengthOrExpression];
  [self.bindings bind:self.styleShadowColorField keyPath:@"style.shadowColor" scope:RDLFieldScopeItem
             kind:RDLFieldKindTextOrExpression];
  [self.bindings bind:self.styleShadowColorWell keyPath:@"style.shadowColor" scope:RDLFieldScopeItem
             kind:RDLFieldKindColor];
  [self.bindings bind:self.styleGradientEndField keyPath:@"style.backgroundGradientEndColor"
            scope:RDLFieldScopeItem kind:RDLFieldKindTextOrExpression];
  [self.bindings bind:self.styleGradientEndWell keyPath:@"style.backgroundGradientEndColor"
            scope:RDLFieldScopeItem kind:RDLFieldKindColor];
  [self.bindings bind:self.styleNumeralLanguageField keyPath:@"style.numeralLanguage" scope:RDLFieldScopeItem
             kind:RDLFieldKindText];
}

- (void)declareBindings {
  self.bindings = [[RDLFieldBindings alloc] init];
  [self.bindings bind:self.hiddenField keyPath:@"hidden" scope:RDLFieldScopeItem
             kind:RDLFieldKindValue values:nil placeholder:@"False"];
  [self.bindings bind:self.hyperlinkField keyPath:@"hyperlink" scope:RDLFieldScopeItem
             kind:RDLFieldKindValue values:nil placeholder:@"https://"];
  [self.bindings bind:self.keepTogetherCheck keyPath:@"keepTogether" scope:RDLFieldScopeItem
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];
  [self.bindings bind:self.resetPageNumberCheck keyPath:@"resetPageNumber" scope:RDLFieldScopeItem
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];
  [self.bindings bind:self.pageBreakPop
          keyPath:@"pageBreak"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.pageBreakPop, RDLPageBreakLocationNone, RDLPageBreakLocationBetween,
                               ^(NSInteger v) { return RDLStringFromPageBreakLocation((RDLPageBreakLocation)v); })
      placeholder:nil];
  [self.bindings bind:self.pageBreakDisabledField keyPath:@"pageBreakDisabled" scope:RDLFieldScopeItem
             kind:RDLFieldKindValue values:nil placeholder:@"False"];
  [self.bindings bind:self.pageNameField keyPath:@"pageName" scope:RDLFieldScopeItem
             kind:RDLFieldKindValue values:nil placeholder:nil];
  [self.bindings bind:self.noRowsMessageField keyPath:@"noRowsMessage" scope:RDLFieldScopeItem
             kind:RDLFieldKindText values:nil placeholder:nil];
  [self.bindings bind:self.layoutDirectionPop
          keyPath:@"layoutDirection"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.layoutDirectionPop, RDLLayoutDirectionLTR, RDLLayoutDirectionRTL,
                               ^(NSInteger v) {
                                 return v == RDLLayoutDirectionRTL ? @"Right to left" : @"Left to right";
                               })
      placeholder:nil];
  [self.bindings bind:self.groupsBeforeRowHeadersField keyPath:@"groupsBeforeRowHeaders" scope:RDLFieldScopeItem
             kind:RDLFieldKindInteger values:nil placeholder:nil];
  for (NSArray *pair in @[ @[ @"repeatColumnHeadersCheck", @"repeatColumnHeaders" ],
                           @[ @"repeatRowHeadersCheck", @"repeatRowHeaders" ],
                           @[ @"fixedColumnHeadersCheck", @"fixedColumnHeaders" ],
                           @[ @"fixedRowHeadersCheck", @"fixedRowHeaders" ],
                           @[ @"omitBorderCheck", @"omitBorderOnPageBreak" ] ])
    [self.bindings bind:[self valueForKey:pair[0]] keyPath:pair[1] scope:RDLFieldScopeItem
               kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];
  [self.bindings bind:self.canGrowCheck keyPath:@"canGrow" scope:RDLFieldScopeItem
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];
  [self.bindings bind:self.canShrinkCheck keyPath:@"canShrink" scope:RDLFieldScopeItem
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];
  [self.bindings bind:self.printOnFirstPageCheck keyPath:@"printOnFirstPage" scope:RDLFieldScopeBand
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];
  [self.bindings bind:self.printOnLastPageCheck keyPath:@"printOnLastPage" scope:RDLFieldScopeBand
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];
  [self.bindings bind:self.initialPageNameField keyPath:@"initialPageName" scope:RDLFieldScopeReport
             kind:RDLFieldKindValue values:nil placeholder:nil];
  [self.bindings bind:self.consumeWhitespaceCheck keyPath:@"consumeContainerWhitespace" scope:RDLFieldScopeReport
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];

  [self.bindings bind:self.leftField keyPath:@"left" scope:RDLFieldScopeItem
             kind:RDLFieldKindNumber];
  [self.bindings bind:self.topField keyPath:@"top" scope:RDLFieldScopeItem
             kind:RDLFieldKindNumber];
  [self.bindings bind:self.widthField keyPath:@"width" scope:RDLFieldScopeItem
             kind:RDLFieldKindNumber];
  [self.bindings bind:self.heightField keyPath:@"height" scope:RDLFieldScopeItem
             kind:RDLFieldKindNumber];

  [self.bindings bind:self.fontField keyPath:@"style.fontFamily" scope:RDLFieldScopeItem
             kind:RDLFieldKindTextOrExpression values:nil placeholder:@"Georgia"];
  [self.bindings bind:self.sizeField keyPath:@"style.fontSize" scope:RDLFieldScopeItem
             kind:RDLFieldKindLengthOrExpression values:nil placeholder:@"10pt"];
  // Popups hold the whole enum vocabulary: a missing value showed the first entry, which the next edit wrote back.
  [self.bindings bind:self.weightPop
          keyPath:@"style.fontWeight"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.weightPop, RDLFontWeightLighter, RDLFontWeightExtraBold,
                               ^(NSInteger v) { return RDLStringFromFontWeight((RDLFontWeight)v); })
      placeholder:nil];
  [self.bindings bind:self.alignPop
          keyPath:@"style.textAlign"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.alignPop, RDLTextAlignGeneral, RDLTextAlignJustify,
                               ^(NSInteger v) { return RDLStringFromTextAlign((RDLTextAlign)v); })
      placeholder:nil];
  [self.bindings bind:self.verticalPop
          keyPath:@"style.verticalAlign"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.verticalPop, RDLVerticalAlignTop, RDLVerticalAlignBottom,
                               ^(NSInteger v) { return RDLStringFromVerticalAlign((RDLVerticalAlign)v); })
      placeholder:nil];
  [self.bindings bind:self.decorationPop
          keyPath:@"style.textDecoration"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.decorationPop, RDLTextDecorationNone, RDLTextDecorationLineThrough,
                               ^(NSInteger v) { return RDLStringFromTextDecoration((RDLTextDecoration)v); })
      placeholder:nil];
  [self.bindings bind:self.italicCheck
          keyPath:@"style.fontStyle"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindCheck
           values:@[ @(RDLFontStyleNormal), @(RDLFontStyleItalic) ]
      placeholder:nil];
  [self.bindings bind:self.textBGField keyPath:@"style.backgroundColor" scope:RDLFieldScopeItem
             kind:RDLFieldKindTextOrExpression];
  // Empty means no padding, RDL's default.
  [self.bindings bind:self.padLeftField keyPath:@"style.paddingLeft" scope:RDLFieldScopeItem
             kind:RDLFieldKindLengthOrExpression values:nil placeholder:@"0pt"];
  [self.bindings bind:self.padRightField keyPath:@"style.paddingRight" scope:RDLFieldScopeItem
             kind:RDLFieldKindLengthOrExpression values:nil placeholder:@"0pt"];
  [self.bindings bind:self.padTopField keyPath:@"style.paddingTop" scope:RDLFieldScopeItem
             kind:RDLFieldKindLengthOrExpression values:nil placeholder:@"0pt"];
  [self.bindings bind:self.padBottomField keyPath:@"style.paddingBottom" scope:RDLFieldScopeItem
             kind:RDLFieldKindLengthOrExpression values:nil placeholder:@"0pt"];
  [self.bindings bind:self.colorField keyPath:@"style.color" scope:RDLFieldScopeItem
             kind:RDLFieldKindTextOrExpression values:nil placeholder:@"#1a1916"];
  [self.bindings bind:self.colorWell keyPath:@"style.color" scope:RDLFieldScopeItem
             kind:RDLFieldKindColor];
  [self.bindings bind:self.formatField keyPath:@"style.format" scope:RDLFieldScopeItem
             kind:RDLFieldKindTextOrExpression];
  // Empty means the report's culture.
  [self.bindings bind:self.languageField keyPath:@"style.language" scope:RDLFieldScopeItem
             kind:RDLFieldKindTextOrExpression values:nil placeholder:nil];

  // MS-RDL draws a Line with its border's colour, width and style.
  [self.bindings bind:self.lineColorField keyPath:@"style.border.color" scope:RDLFieldScopeItem
             kind:RDLFieldKindText values:nil placeholder:@"#1a1916"];
  [self.bindings bind:self.lineWidthField keyPath:@"style.border.width" scope:RDLFieldScopeItem
             kind:RDLFieldKindLengthOrExpression values:nil placeholder:@"1pt"];
  // Edge treatments past Solid draw a stroked line solid, so they aren't offered.
  [self.bindings bind:self.lineDashPop
          keyPath:@"style.border.style"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.lineDashPop, RDLBorderStyleNone, RDLBorderStyleSolid,
                               ^(NSInteger v) { return RDLStringFromBorderStyle((RDLBorderStyle)v); })
      placeholder:nil];
  [self.bindings bind:self.rectBGField keyPath:@"style.backgroundColor" scope:RDLFieldScopeItem
             kind:RDLFieldKindTextOrExpression];
  [self.bindings bind:self.bgColorWell keyPath:@"style.backgroundColor" scope:RDLFieldScopeItem
             kind:RDLFieldKindColor];

  [self.bindings bind:self.imageValueField keyPath:@"value" scope:RDLFieldScopeItem
             kind:RDLFieldKindValue];
  [self.bindings bind:self.imageSourcePop
          keyPath:@"source"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.imageSourcePop, RDLImageSourceExternal, RDLImageSourceDatabase,
                               ^(NSInteger v) { return RDLStringFromImageSource((RDLImageSource)v); })
      placeholder:nil];
  [self.bindings bind:self.imageSizingPop
          keyPath:@"sizing"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.imageSizingPop, RDLImageSizingAutoSize, RDLImageSizingClip,
                               ^(NSInteger v) { return RDLWordsOfName(RDLStringFromImageSizing((RDLImageSizing)v)); })
      placeholder:nil];
  [self.imageMimePop removeAllItems];
  [self.imageMimePop addItemsWithTitles:RDLImageMIMETypes()];
  [self.bindings bind:self.imageMimePop keyPath:@"mimeType" scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpTitle];

  [self.bindings bind:self.codeSymbologyPop
          keyPath:@"symbology"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.codeSymbologyPop, RDLBarcodeSymbologyQRCode, RDLBarcodeSymbologyPDF417,
                               ^(NSInteger v) { return RDLTitleOfBarcodeSymbology((RDLBarcodeSymbology)v); })
      placeholder:nil];
  [self.bindings bind:self.codeValueField keyPath:@"value" scope:RDLFieldScopeItem kind:RDLFieldKindValue];
  [self.bindings bind:self.codeResolutionField keyPath:@"resolution" scope:RDLFieldScopeItem
             kind:RDLFieldKindValue values:nil placeholder:nil];

  // A file beside this report, without .rdl, as MS-RDL writes it.
  [self.bindings bind:self.subreportNameField keyPath:@"reportName" scope:RDLFieldScopeItem
             kind:RDLFieldKindText];
  [self.bindings bind:self.subreportNoRowsField keyPath:@"noRowsMessage" scope:RDLFieldScopeItem
             kind:RDLFieldKindText values:nil placeholder:nil];
  [self.bindings bind:self.subreportOmitBorderCheck keyPath:@"omitBorderOnPageBreak" scope:RDLFieldScopeItem
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];
  [self.bindings bind:self.subreportMergeCheck keyPath:@"mergeTransactions" scope:RDLFieldScopeItem
             kind:RDLFieldKindCheck values:@[ @NO, @YES ] placeholder:nil];

  [self.bindings bind:self.chartDatasetPop keyPath:@"dataSetName" scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpTitle];
  [self.bindings bind:self.titleField keyPath:@"title" scope:RDLFieldScopeItem
             kind:RDLFieldKindText];
  // From the enum, not the XIB: an unlisted type showed as Column and was written back on the next edit.
  [self.chartKindPop removeAllItems];
  NSMutableArray<NSNumber *> *chartTypes = [NSMutableArray array];
  for (RDLChartType type = RDLChartTypeColumn; type <= RDLChartTypeRadar; type++) {
    [self.chartKindPop addItemWithTitle:RDLStringFromChartType(type)];
    [chartTypes addObject:@(type)];
  }
  [self.bindings bind:self.chartKindPop keyPath:@"chartType" scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:chartTypes
      placeholder:nil];
  [self.bindings bind:self.chartSubtypePop
          keyPath:@"subtype"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.chartSubtypePop, RDLChartSubtypePlain, RDLChartSubtypeStepped,
                               ^(NSInteger v) { return RDLWordsOfName(RDLStringFromChartSubtype((RDLChartSubtype)v)); })
      placeholder:nil];
  [self.bindings bind:self.chartPalettePop
          keyPath:@"palette"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.chartPalettePop, RDLChartPaletteDefault, RDLChartPaletteSeaGreen,
                               ^(NSInteger v) { return RDLWordsOfName(RDLStringFromChartPalette((RDLChartPalette)v)); })
      placeholder:nil];
  [self.bindings bind:self.chartTitlePositionPop
          keyPath:@"titlePosition"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.chartTitlePositionPop, RDLChartTitlePositionTopCenter, RDLChartTitlePositionBottomLeft,
                               ^(NSInteger v) {
                                 return RDLWordsOfName(RDLStringFromChartTitlePosition((RDLChartTitlePosition)v));
                               })
      placeholder:nil];
  // The model stores hidden; the box shows shown.
  [self.bindings bind:self.showLegendCheck keyPath:@"legendHidden" scope:RDLFieldScopeItem
             kind:RDLFieldKindCheck values:@[ @YES, @NO ] placeholder:nil];
  [self.bindings bind:self.legendPositionPop
          keyPath:@"legendPosition"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.legendPositionPop, RDLChartLegendPositionTopLeft, RDLChartLegendPositionBottomRight,
                               ^(NSInteger v) {
                                 return RDLWordsOfName(RDLStringFromChartLegendPosition((RDLChartLegendPosition)v));
                               })
      placeholder:nil];
  [self.bindings bind:self.legendLayoutPop
          keyPath:@"legendLayout"
            scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpIndex
           values:RDLFillPopUp(self.legendLayoutPop, RDLChartLegendLayoutAutoTable, RDLChartLegendLayoutTallTable,
                               ^(NSInteger v) {
                                 return RDLWordsOfName(RDLStringFromChartLegendLayout((RDLChartLegendLayout)v));
                               })
      placeholder:nil];
  [self.bindings bind:self.noDataMessageField keyPath:@"noDataMessage" scope:RDLFieldScopeItem
             kind:RDLFieldKindValue values:nil placeholder:nil];
  [self.bindings bind:self.catField keyPath:@"categoryField" scope:RDLFieldScopeItem
             kind:RDLFieldKindText];
  [self.bindings bind:self.valField keyPath:@"valueField" scope:RDLFieldScopeItem
             kind:RDLFieldKindText];

  [self.bindings bind:self.tablixDatasetPop keyPath:@"dataSetName" scope:RDLFieldScopeItem
             kind:RDLFieldKindPopUpTitle];

  [self.bindings bind:self.bandHField keyPath:@"height" scope:RDLFieldScopeBand
             kind:RDLFieldKindNumber];
  [self.bindings bind:self.docNameField keyPath:@"name" scope:RDLFieldScopeReport
             kind:RDLFieldKindText];
  [self.bindings bind:self.authorField keyPath:@"author" scope:RDLFieldScopeReport
             kind:RDLFieldKindText];
  // Every measurement box is read and written in the report's unit.
  [self.bindings bind:self.unitPop keyPath:@"unit" scope:RDLFieldScopeReport
             kind:RDLFieldKindPopUpIndex
           values:@[ @(RDLReportUnitInch), @(RDLReportUnitCentimeter) ]
      placeholder:nil];
  [self.bindings bind:self.docLanguageField keyPath:@"language" scope:RDLFieldScopeReport
             kind:RDLFieldKindValue values:nil placeholder:RDLHostLanguage()];
  [self.bindings bind:self.descField keyPath:@"reportDescription" scope:RDLFieldScopeReport
             kind:RDLFieldKindText];
  [self.bindings bind:self.headerHField keyPath:@"pageHeader.height" scope:RDLFieldScopeReport
             kind:RDLFieldKindNumber];
  [self.bindings bind:self.bodyHField keyPath:@"body.height" scope:RDLFieldScopeReport
             kind:RDLFieldKindNumber];
  [self.bindings bind:self.footerHField keyPath:@"pageFooter.height" scope:RDLFieldScopeReport
             kind:RDLFieldKindNumber];
}

static NSArray<NSNumber *> *RDLFillPopUp(NSPopUpButton *pop, NSInteger first, NSInteger last,
                                         NSString *(^name)(NSInteger)) {
  [pop removeAllItems];
  NSMutableArray<NSNumber *> *values = [NSMutableArray array];
  for (NSInteger value = first; value <= last; value++) {
    [pop addItemWithTitle:name(value) ?: @""];
    [values addObject:@(value)];
  }
  return values;
}

@end
