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

#pragma clang diagnostic ignored "-Wobjc-protocol-method-implementation"

@implementation RDLInspectorView (RDLPaper)

#pragma mark - The paper

- (void)fillPaper:(RDLPage *)page {
  RDLPaperSize *size = [page matchingStandardSize];
  NSUInteger sizeIndex = size ? [[RDLPage standardSizes] indexOfObject:size] : NSNotFound;
  [self.pagePop selectItemAtIndex:sizeIndex != NSNotFound ? (NSInteger)sizeIndex : [self.pagePop numberOfItems] - 1];
  [self.orientationPop selectItemAtIndex:[page isLandscape] ? 1 : 0];
  [self.paperWidthField setStringValue:[self stringFromInches:page.pageWidth]];
  [self.paperHeightField setStringValue:[self stringFromInches:page.pageHeight]];
  [self.leftMarginField setStringValue:[self stringFromInches:page.leftMargin]];
  [self.rightMarginField setStringValue:[self stringFromInches:page.rightMargin]];
  [self.topMarginField setStringValue:[self stringFromInches:page.topMargin]];
  [self.bottomMarginField setStringValue:[self stringFromInches:page.bottomMargin]];
  [self.columnsField setStringValue:[NSString stringWithFormat:@"%ld", (long)MAX(page.columns, (NSInteger)1)]];
  [self.columnSpacingField setStringValue:[self stringFromInches:page.columnSpacing]];
  [self.pageBGField setStringValue:page.style.backgroundColor ?: @""];
}

- (CGFloat)inchesInField:(NSTextField *)field {
  return RDLInchesFromUnits([[field stringValue] doubleValue], self.context.report.unit);
}

// Through the editor, which keeps the body's width in step with the page.
- (BOOL)applyPaperControl:(id)sender {
  RDLEditor *editor = self.context.editor;
  RDLPage *page = self.context.report.page;
  if (sender == self.pagePop) {
    NSArray<RDLPaperSize *> *sizes = [RDLPage standardSizes];
    NSInteger i = [self.pagePop indexOfSelectedItem];
    if (i >= 0 && i < (NSInteger)[sizes count]) {
      CGFloat shorter = sizes[(NSUInteger)i].width;
      CGFloat longer = sizes[(NSUInteger)i].height;
      BOOL landscape = [page isLandscape];
      [editor setPageWidth:landscape ? longer : shorter height:landscape ? shorter : longer];
    }
  } else if (sender == self.orientationPop) {
    BOOL landscape = [self.orientationPop indexOfSelectedItem] == 1;
    if (landscape != [page isLandscape])
      [editor setPageWidth:page.pageHeight height:page.pageWidth];
  } else if (sender == self.paperWidthField || sender == self.paperHeightField) {
    [editor setPageWidth:[self inchesInField:self.paperWidthField] height:[self inchesInField:self.paperHeightField]];
  } else if (sender == self.leftMarginField) {
    [editor setMargin:[self inchesInField:sender] forEdge:RDLBoxEdgeLeft];
  } else if (sender == self.rightMarginField) {
    [editor setMargin:[self inchesInField:sender] forEdge:RDLBoxEdgeRight];
  } else if (sender == self.topMarginField) {
    [editor setMargin:[self inchesInField:sender] forEdge:RDLBoxEdgeTop];
  } else if (sender == self.bottomMarginField) {
    [editor setMargin:[self inchesInField:sender] forEdge:RDLBoxEdgeBottom];
  } else if (sender == self.columnsField || sender == self.columnSpacingField) {
    [editor setColumns:[[self.columnsField stringValue] integerValue]
               spacing:[self inchesInField:self.columnSpacingField]];
  } else if (sender == self.pageBGField) {
    [editor setPageBackgroundColor:[[self.pageBGField stringValue]
                                       stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]]];
  } else {
    return NO;
  }
  // A value the editor refused or corrected shows as it is.
  [self fillPaper:page];
  return YES;
}

// Set once: it belongs to the attribute, not the selection.
- (void)applyExpressionContexts {
  self.valueField.expressionContext = RDLExpressionContextText;
  self.fontField.expressionContext = RDLExpressionContextText;
  self.colorField.expressionContext = RDLExpressionContextColor;
  self.rectBGField.expressionContext = RDLExpressionContextColor;
  self.formatField.expressionContext = RDLExpressionContextText;
  self.languageField.expressionContext = RDLExpressionContextText;
  self.docLanguageField.expressionContext = RDLExpressionContextText;
  self.sizeField.expressionContext = RDLExpressionContextLength;
  self.hiddenField.expressionContext = RDLExpressionContextBoolean;
  self.hyperlinkField.expressionContext = RDLExpressionContextText;
  self.pageBreakDisabledField.expressionContext = RDLExpressionContextBoolean;
  self.pageNameField.expressionContext = RDLExpressionContextText;
  self.initialPageNameField.expressionContext = RDLExpressionContextText;
  self.noRowsMessageField.expressionContext = RDLExpressionContextText;
  self.noDataMessageField.expressionContext = RDLExpressionContextText;
  self.imageValueField.expressionContext = RDLExpressionContextText;
  self.subreportNoRowsField.expressionContext = RDLExpressionContextText;
}

- (RDLExpressionField *)expressionFieldForButton:(id)sender {
  if (sender == self.valueExprButton) return self.valueField;
  if (sender == self.fontExprButton) return self.fontField;
  if (sender == self.colorExprButton) return self.colorField;
  if (sender == self.formatExprButton) return self.formatField;
  if (sender == self.languageExprButton) return self.languageField;
  if (sender == self.docLanguageExprButton) return self.docLanguageField;
  if (sender == self.rectBGExprButton) return self.rectBGField;
  if (sender == self.textBGExprButton) return self.textBGField;
  if (sender == self.sizeExprButton) return self.sizeField;
  if (sender == self.padLeftExprButton) return self.padLeftField;
  if (sender == self.padRightExprButton) return self.padRightField;
  if (sender == self.padTopExprButton) return self.padTopField;
  if (sender == self.padBottomExprButton) return self.padBottomField;
  if (sender == self.lineWidthExprButton) return self.lineWidthField;
  if (sender == self.hiddenExprButton) return self.hiddenField;
  if (sender == self.hyperlinkExprButton) return self.hyperlinkField;
  if (sender == self.pageBreakDisabledExprButton) return self.pageBreakDisabledField;
  if (sender == self.pageNameExprButton) return self.pageNameField;
  if (sender == self.initialPageNameExprButton) return self.initialPageNameField;
  if (sender == self.noRowsMessageExprButton) return self.noRowsMessageField;
  if (sender == self.noDataMessageExprButton) return self.noDataMessageField;
  if (sender == self.imageValueExprButton) return self.imageValueField;
  if (sender == self.subreportNoRowsExprButton) return self.subreportNoRowsField;
  if (sender == self.codeValueExprButton) return self.codeValueField;
  if (sender == self.codeResolutionExprButton) return self.codeResolutionField;
  return nil;
}

- (void)editBorders:(id)sender {
  (void)sender;
  RDLItem *item = [self.context selectedItem];
  BOOL accepted = item != nil ? [RDLBordersEditor runForItem:item context:self.context]
                              : [RDLBordersEditor runForSelectedEmptyCellInContext:self.context];
  if (accepted)
    [self reload];
}

// Shown only where the contents' own section doesn't offer it; the box resized so no gap is left.
- (void)showCellBorders:(BOOL)shown {
  [self.cellBordersButton setHidden:!shown];
  // Autoresizing moved the width field out of the box on shrink, so the next height came out short.
  [self.cellBox setAutoresizesSubviews:NO];
  NSRect button = [self.cellBordersButton frame];
  CGFloat gap = NSMinY(button) - NSMaxY([self.cellWidthField frame]);
  NSRect box = [self.cellBox frame];
  box.size.height = shown ? NSMaxY(button) + gap : NSMinY(button);
  [self.cellBox setFrame:box];
}

// nil leaves it to the report's only dataset.
- (NSString *)dataSetNameReadBy:(RDLItem *)item {
  if ([item isKindOfClass:[RDLDataRegion class]])
    return [(RDLDataRegion *)item dataSetName];
  return [self.context.report tablixHoldingItem:item].dataSetName;
}

- (void)editExpression:(id)sender {
  RDLExpressionField *field = [self expressionFieldForButton:sender];
  if (field == nil)
    return;
  NSString *edited = [RDLExpressionEditor runForSource:[field stringValue]
                                               context:field.expressionContext
                                                report:self.context.report
                                           dataSetName:[self dataSetNameReadBy:[self.context selectedItem]]];
  if (edited == nil)
    return;
  [field setStringValue:edited];
  // Through the same path as typing, so it is one undoable edit.
  [self changed:field];
}

#pragma mark - Font and rich text panels

// The font panel's action arrives through the responder chain, so this view must take first responder.
- (BOOL)acceptsFirstResponder {
  return YES;
}

- (void)openFontPanel:(id)sender {
  RDLItem *item = [self.context selectedItem];
  if (item == nil)
    return;
  NSFontManager *manager = [NSFontManager sharedFontManager];
  NSDictionary *attrs = [RDLTextAttributes attributesForStyle:item.style
                                              paragraphAlign:RDLTextAlignUnspecified
                                                       scale:1.0];
  NSFont *font = attrs[NSFontAttributeName];
  if (font)
    [manager setSelectedFont:font isMultiple:NO];
  [manager setAction:@selector(changeFont:)];
  // Not -setTarget: (a macOS convenience): GNUstep's font manager sends to nil, down the responder chain.
  [[self window] makeFirstResponder:self];
  [[manager fontPanel:YES] orderFront:sender];
}

// One undo step for the whole font.
- (void)changeFont:(id)sender {
  RDLItem *item = [self.context selectedItem];
  if (item == nil)
    return;
  NSDictionary *attrs = [RDLTextAttributes attributesForStyle:item.style
                                              paragraphAlign:RDLTextAlignUnspecified
                                                       scale:1.0];
  NSFont *current = attrs[NSFontAttributeName];
  NSFont *chosen = current ? [sender convertFont:current] : [sender selectedFont];
  if (chosen == nil)
    return;

  NSFontManager *manager = [NSFontManager sharedFontManager];
  NSFontTraitMask traits = [manager traitsOfFont:chosen];
  RDLEditor *editor = self.context.editor;
  [editor beginGroup:@"Font"];
  [editor setValue:[chosen familyName] forKeyPath:@"style.fontFamily" ofItem:item];
  [editor setValue:[RDLLength points:[chosen pointSize]]
        forKeyPath:@"style.fontSize"
            ofItem:item];
  [editor setValue:@((traits & NSBoldFontMask) ? RDLFontWeightBold : RDLFontWeightNormal)
        forKeyPath:@"style.fontWeight"
            ofItem:item];
  [editor setValue:@((traits & NSItalicFontMask) ? RDLFontStyleItalic : RDLFontStyleNormal)
        forKeyPath:@"style.fontStyle"
            ofItem:item];
  [editor endGroup];
  [self reload];
}

- (void)editRichText:(id)sender {
  RDL_UNUSED(sender);
  RDLItem *item = [self.context selectedItem];
  if (![item isKindOfClass:[RDLTextbox class]])
    return;
  if ([RDLRichTextEditor runForTextbox:(RDLTextbox *)item context:self.context])
    [self reload];
}

@end
