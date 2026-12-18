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

@implementation RDLInspectorView (RDLApply)

#pragma mark - Apply (UI → model)

- (void)controlTextDidEndEditing:(NSNotification *)obj {
  [self changed:[obj object]];
}

// Expression completion (XPath-editor style): `!` pops the member list, and
// Escape completes function names, in any inspector text field.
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

// Controls whose state follows another's value.
- (void)syncDependentControls {
  RDLItem *it = [self.context selectedItem];
  if ([it isKindOfClass:[RDLImage class]]) {
    // The report's pictures are what an Embedded image shows, and a type is
    // what a Database image's bytes need.
    RDLImageSource source = [(RDLImage *)it source];
    [self.imageEmbeddedPop setEnabled:source == RDLImageSourceEmbedded];
    [self.imageImportButton setEnabled:source == RDLImageSourceEmbedded];
    [self.imageMimePop setEnabled:source == RDLImageSourceDatabase];
    return;
  }
  if (![it isKindOfClass:[RDLChart class]])
    return;
  RDLChart *chart = (RDLChart *)it;
  // A title's position is written with the title, and there may be none.
  [self.chartTitlePositionPop setEnabled:chart.chartTitle != nil];
  // Only a Custom palette reads its colours; the button says how many there are.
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

  // Most fields are a plain read-and-write of one model value. A change like
  // that does not reload the inspector, so what depends on it is updated here.
  if ([self.bindings applyControl:sender editor:editor item:it bandKey:sel.bandKey]) {
    [self syncDependentControls];
    return;
  }

  // The rest are composites: each writes more than one property and must undo
  // as a single step.
  if (sender == self.nameField && it != nil) {
    // A name that is not an RDL name, or is another item's, is refused and the
    // field goes back to the name the item has.
    NSString *name = [[self.nameField stringValue]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    // The name it already has: nothing to take, and nothing to say. Return
    // applies the field and then ends its editing, which applies it again --
    // by then holding the old name, put back by the refusal -- and saying
    // "nothing wrong" here cleared the reason the moment it was given.
    if ([name isEqualToString:it.name ?: @""])
      return;
    // Refused in words, not in a beep: a name with a space in it is the
    // commonest thing to type, and being handed the old name back with no
    // reason reads as the field having eaten the edit.
    NSString *why = [self.context.report whyItemName:name isRefusedFor:it];
    [self sayAboutTheName:why];
    if (why != nil || ![editor renameItem:it to:name]) {
      NSBeep();
      [self.nameField setStringValue:it.name ?: @""];
    }
    return;
  }
  if (sender == self.valueField && it != nil) {
    // -controlTextDidEndEditing: fires whenever the field resigns first
    // responder, not only when something was typed, and opening the rich-text
    // panel is enough to do that. -setPlainValue:ofItem: is the one that knows
    // an unchanged value is not an edit and must leave the runs alone.
    [editor setPlainValue:[self.valueField stringValue] ofItem:it];
    return;
  }

  if (sender == self.bandBGField && sel.scope == RDLSelectionScopeBand) {
    // Read before anything changes: making the style is an edit, the inspector
    // reloads on it, and the field then shows the colour the band had -- none.
    NSString *color = [[self.bandBGField stringValue]
        stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];
    [editor setBackgroundColor:color ofBandWithKey:sel.bandKey];
    return;
  }

  // Page dimensions and margins carry the body width with them, so the
  // dependency lives in RDLEditor rather than here.
  if ([self applyCellControl:sender] || [self applyRowHeightControl:sender] ||
      [self applyToggleControl:sender item:it] || [self applyHideDuplicatesControl:sender item:it] ||
      [self applyEmbeddedImageControl:sender item:it])
    return;
  [self applyPaperControl:sender];
}

@end
