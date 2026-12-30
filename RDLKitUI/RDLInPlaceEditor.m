#import "RDLInPlaceEditor.h"
#import "RDLEditor.h"
#import "RDLPageGeometry.h"
#import "RDLEditingContext.h"
#import "RDLExpressionHelper.h"
#import "RDLCompatibility.h"
#import <objc/runtime.h>

@interface RDLInPlaceEditor () <NSTextFieldDelegate>
@end

@implementation RDLInPlaceEditor {
  RDLEditingContext *_ctx;
  NSView *_hostView;
  NSTextField *_editorField;
  RDLItem *_editItem;
  BOOL _editorCancelled;
  BOOL _editorStarting; // ignore end-editing fired while the session begins
  BOOL _completing;     // Cocoa re-posts controlTextDidChange: during complete:
}

- (instancetype)initWithContext:(RDLEditingContext *)context hostView:(NSView *)hostView {
  self = [super init];
  if (self) {
    _ctx = context;
    _hostView = hostView;
  }
  return self;
}

- (BOOL)isEditing {
  return _editorField != nil;
}

- (RDLItem *)editingItem {
  return _editorField ? _editItem : nil;
}

- (void)beginEditingItem:(RDLItem *)item itemRect:(NSRect)itemRect point:(NSPoint)point {
  [self beginEditingHit:item rect:itemRect point:point];
}

- (void)beginEditingItem:(RDLItem *)item {
  NSRect r;
  if (item && [[_host editorGeometry] findRectOfItem:item rect:&r])
    [self beginEditingHit:item rect:r point:NSMakePoint(NSMinX(r) + 1, NSMinY(r) + 1)];
}

- (void)beginEditingHit:(RDLItem *)hit rect:(NSRect)itemRect point:(NSPoint)p {
  if ([hit isKindOfClass:[RDLTablix class]]) {
    RDLTablix *tablixHit = (RDLTablix *)hit;
    NSUInteger row = 0, column = 0;
    if ([RDLTablixGeometry tablix:tablixHit itemRect:itemRect point:p row:&row column:&column]) {
      RDLItem *content = [RDLTablixGeometry itemOf:tablixHit inRow:row column:column];
      if ([content isKindOfClass:[RDLTextbox class]])
        [self beginEditingHit:content
                         rect:[RDLTablixGeometry mergedCellRectOf:tablixHit
                                                         itemRect:itemRect
                                                              row:row
                                                           column:column]
                        point:p];
    }
    return;
  }
  if ([hit isKindOfClass:[RDLSubreport class]]) {
    // A subreport's contents belong to another file, opened in its own window.
    [NSApp sendAction:@selector(editSubreport:) to:nil from:nil];
    return;
  }
  // The text field below would ask any of these for a textbox's text.
  if ([hit isKindOfClass:[RDLLine class]] || [hit isKindOfClass:[RDLChart class]] ||
      [hit isKindOfClass:[RDLUnsupportedItem class]] || [hit isKindOfClass:[RDLBarcode class]])
    return;
  NSRect r = NSInsetRect(itemRect, -1, -1);
  [self startFieldForItem:hit
                    rect:r
                 initial:[(RDLTextbox *)hit textAsWritten]
                    font:[RDLTextAttributes fontForStyle:hit.style scale:_ctx.zoom]
                   align:[RDLTextAttributes textAlignmentForAlign:hit.style.textAlign]
                   color:RDLColorFromHex(hit.style.color)];
}

// `rect` is in model space but the field is a real subview, so zoom is applied here; minimum height is in screen points.
- (void)startFieldForItem:(RDLItem *)it
                    rect:(NSRect)modelRect
                 initial:(NSString *)text
                    font:(NSFont *)font
                   align:(NSTextAlignment)align
                   color:(NSColor *)color {
  [self commit];
  CGFloat zoom = _ctx.zoom > 0 ? _ctx.zoom : 1.0;
  NSRect rect = NSMakeRect(NSMinX(modelRect) * zoom, NSMinY(modelRect) * zoom,
                           NSWidth(modelRect) * zoom, NSHeight(modelRect) * zoom);
  rect.size.height = MAX(NSHeight(rect), 19);
  _editItem = it;
  _editorCancelled = NO;
  _editorStarting = YES;
  NSTextField *f = [[NSTextField alloc] initWithFrame:rect];
  [f setStringValue:text ?: @""];
  [f setFont:font];
  [f setAlignment:align];
  if (color)
    [f setTextColor:color];
  [f setDelegate:self];
  [f setBezeled:YES];
  [_hostView addSubview:f];
  _editorField = f;
  // Not -selectText:: on Cocoa it ends the session makeFirstResponder: just began, tearing the editor down unseen.
  if ([[_hostView window] makeFirstResponder:f]) {
    NSText *fe = [f currentEditor];
    [fe setSelectedRange:NSMakeRange(0, [[fe string] length])];
  }
  _editorStarting = NO;
  [_host editorSessionDidChange];
}

- (void)tearDownEditor {
  if (_editorField) {
    [_editorField removeFromSuperview];
    _editorField = nil;
  }
  _editItem = nil;
  [_host editorSessionDidChange];
}

- (void)commit {
  if (_editorField == nil)
    return;
  NSString *text = [_editorField stringValue];
  RDLItem *it = _editItem;
  BOOL cancelled = _editorCancelled;
  [self tearDownEditor];
  if (cancelled || it == nil)
    return;
  [_ctx.editor setPlainValue:text ofItem:it];
}

- (RDLTextbox *)textboxBeside:(RDLItem *)item forward:(BOOL)forward {
  RDLTablix *tablix = nil;
  if ([_ctx.report cellContainingItem:item tablix:&tablix] == nil)
    return nil;
  NSMutableArray<RDLItem *> *boxes = [NSMutableArray array];
  for (NSArray<RDLTablixCell *> *row in tablix.cornerRows)
    for (RDLTablixCell *cell in row)
      if ([cell.item isKindOfClass:[RDLTextbox class]])
        [boxes addObject:cell.item];
  for (RDLTablixRow *row in tablix.tablixBody.rows)
    for (RDLTablixCell *cell in row.cells)
      if ([cell.item isKindOfClass:[RDLTextbox class]])
        [boxes addObject:cell.item];
  NSUInteger here = [boxes indexOfObjectIdenticalTo:item], count = [boxes count];
  if (here == NSNotFound || count < 2)
    return nil;
  return (RDLTextbox *)boxes[forward ? (here + 1) % count : (here + count - 1) % count];
}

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
  RDL_UNUSED(control);
  RDL_UNUSED(words);
  if (index)
    *index = 0;
  RDLExpressionScope *scope = [RDLExpressionScope scopeForItem:_editItem inReport:_ctx.report];
  return RDLExpressionCompletions([textView string], charRange, scope);
}

- (BOOL)control:(NSControl *)control
           textView:(NSTextView *)textView
    doCommandBySelector:(SEL)commandSelector {
  RDL_UNUSED(textView);
  // Escape is cancelOperation: on macOS, complete: in GNUstep's key bindings. Compared by name, not ==.
  BOOL escape = sel_isEqual(commandSelector, @selector(cancelOperation:));
#ifdef GNUSTEP
  escape = escape || sel_isEqual(commandSelector, @selector(complete:));
#endif
  if (control == _editorField && escape) {
    _editorCancelled = YES;
    [self tearDownEditor];
    [[_hostView window] makeFirstResponder:_hostView];
    return YES;
  }
  return NO;
}

- (void)controlTextDidEndEditing:(NSNotification *)n {
  if ([n object] != _editorField)
    return;
  // Cocoa can end and restart the session during setup; committing here would tear the editor down.
  if (_editorStarting)
    return;
  RDLItem *it = _editItem;
  NSInteger movement = [[[n userInfo] objectForKey:@"NSTextMovement"] integerValue];
  [self commit];
  RDLTextbox *next = movement == NSTabTextMovement || movement == NSBacktabTextMovement
                         ? [self textboxBeside:it forward:movement == NSTabTextMovement]
                         : nil;
  if (next != nil)
    [self beginEditingItem:next];
  else
    [[_hostView window] makeFirstResponder:_hostView];
}

@end
