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

@implementation RDLInspectorView (RDLApply)

#pragma mark - Apply (UI → model)

- (void)controlTextDidEndEditing:(NSNotification *)obj {
  [self changed:[obj object]];
}

// `!` pops the member list and Escape completes function names.
- (void)controlTextDidChange:(NSNotification *)n {
  if (_completing)
    return;
  if (!RDLIsTypingEvent())
    return;
  NSTextView *tv = [[n userInfo] objectForKey:@"NSFieldEditor"];
  if (tv && RDLShouldAutoComplete([tv string], [tv selectedRange])) {
    _completing = YES;
    [tv complete:nil];
    _completing = NO;
  }
}

- (NSArray *)control:(NSControl *)control
               textView:(NSTextView *)textView
            completions:(NSArray *)words
    forPartialWordRange:(NSRange)charRange
    indexOfSelectedItem:(RDLCompletionIndex *)index {
  (void)control;
  (void)words;
  if (index)
    *index = 0;
  RDLExpressionScope *scope = [RDLExpressionScope scopeForItem:[self.context selectedItem] inReport:self.context.report];
  return RDLExpressionCompletions([textView string], charRange, scope);
}

- (void)syncDependentControls {
  RDLItem *it = [self.context selectedItem];
  if ([it isKindOfClass:[RDLImage class]]) {
    RDLImageSource source = [(RDLImage *)it source];
    [self.imageEmbeddedPop setEnabled:source == RDLImageSourceEmbedded];
    [self.imageImportButton setEnabled:source == RDLImageSourceEmbedded];
    [self.imageMimePop setEnabled:source == RDLImageSourceDatabase];
    return;
  }
  if (![it isKindOfClass:[RDLChart class]])
    return;
  RDLChart *chart = (RDLChart *)it;
  [self.chartTitlePositionPop setEnabled:chart.chartTitle != nil];
  NSUInteger colors = [chart.customPaletteColors count];
  [self.customColorsButton setEnabled:chart.palette == RDLChartPaletteCustom];
  [self.customColorsButton setTitle:colors ? [NSString stringWithFormat:@"Custom Colours (%lu)…", (unsigned long)colors]
                                       : @"Custom Colours…"];
}

- (void)changed:(id)sender {
  if (_reloading)
    return;
  _applying = YES;
  [self applyChangeFrom:sender];
  _applying = NO;
}

- (void)applyChangeFrom:(id)sender {
  RDLEditor *editor = self.context.editor;
  RDLSelection *sel = self.context.selection;
  RDLItem *it = [self.context selectedItem];

  // A plain write doesn't reload the inspector, so dependents are updated here.
  if ([self.bindings applyControl:sender editor:editor item:it bandKey:sel.bandKey]) {
    [self syncDependentControls];
    return;
  }

  // Composites write several properties and must undo as one step.
  if (sender == self.nameField && it != nil) {
    // An invalid or duplicate name is refused and the field reverts.
    NSString *name = [[self.nameField stringValue]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    // Return applies the field twice (again on end editing); clearing the reason here erased it at once.
    if ([name isEqualToString:it.name ?: @""])
      return;
    // Refused with a reason, not a beep.
    NSString *why = [self.context.report whyItemName:name isRefusedFor:it];
    [self sayAboutTheName:why];
    if (why != nil || ![editor renameItem:it to:name]) {
      NSBeep();
      [self.nameField setStringValue:it.name ?: @""];
    }
    return;
  }
  if (sender == self.valueField && it != nil) {
    // Fires on any resign (opening the rich-text panel too); -setPlainValue:ofItem: leaves runs alone when unchanged.
    [editor setPlainValue:[self.valueField stringValue] ofItem:it];
    return;
  }

  if (sender == self.bandBGField && sel.scope == RDLSelectionScopeBand) {
    // Read first: making the style is an edit that reloads the inspector and resets the field.
    NSString *color = [[self.bandBGField stringValue]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    [editor setBackgroundColor:color ofBandWithKey:sel.bandKey];
    return;
  }

  // Page dimensions carry the body width, a dependency kept in RDLEditor.
  if ([self applyCellControl:sender] || [self applyRowHeightControl:sender] ||
      [self applyToggleControl:sender item:it] || [self applyHideDuplicatesControl:sender item:it] ||
      [self applyEmbeddedImageControl:sender item:it])
    return;
  [self applyPaperControl:sender];
}

@end
