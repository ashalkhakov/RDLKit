/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLBordersEditor.h"
#import "RDLKitUIBundle.h"
#import "RDLEditingContext.h"
#import "RDLEditor.h"
#import "RDLInspectorFields.h"
#import "RDLPane.h"

// Row order: the default, then the four edges.
static const RDLBoxEdge kRDLBorderRows[] = {RDLBoxEdgeUnspecified, RDLBoxEdgeTop, RDLBoxEdgeBottom,
                                            RDLBoxEdgeLeft, RDLBoxEdgeRight};
static const NSUInteger kRDLBorderRowCount = sizeof(kRDLBorderRows) / sizeof(kRDLBorderRows[0]);

static NSString *RDLBorderKeyPath(RDLBoxEdge edge) {
  switch (edge) {
  case RDLBoxEdgeTop:
    return @"style.borderTop";
  case RDLBoxEdgeBottom:
    return @"style.borderBottom";
  case RDLBoxEdgeLeft:
    return @"style.borderLeft";
  case RDLBoxEdgeRight:
    return @"style.borderRight";
  case RDLBoxEdgeUnspecified:
    break;
  }
  return @"style.border";
}

// Such an edge is removed rather than written as an empty element.
static BOOL RDLBorderStatesNothing(RDLBorder *b) {
  return b == nil || (b.style == RDLBorderStyleUnspecified && b.width == nil && [b.color length] == 0);
}

static BOOL RDLBordersEqual(RDLBorder *a, RDLBorder *b) {
  if (RDLBorderStatesNothing(a) && RDLBorderStatesNothing(b))
    return YES;
  if (RDLBorderStatesNothing(a) || RDLBorderStatesNothing(b))
    return NO;
  NSString *wa = [a.width stringValue] ?: @"", *wb = [b.width stringValue] ?: @"";
  return a.style == b.style && [wa isEqualToString:wb] &&
         [(a.color ?: @"") isEqualToString:(b.color ?: @"")];
}

@interface RDLBordersEditor ()
@property (nonatomic, strong) IBOutlet NSWindow *window;
@property (nonatomic, strong) IBOutlet NSTextField *messageLabel;
@property (nonatomic, strong) IBOutlet NSPopUpButton *defaultStylePop, *topStylePop, *bottomStylePop;
@property (nonatomic, strong) IBOutlet NSPopUpButton *leftStylePop, *rightStylePop;
@property (nonatomic, strong) IBOutlet NSTextField *defaultWidthField, *topWidthField, *bottomWidthField;
@property (nonatomic, strong) IBOutlet NSTextField *leftWidthField, *rightWidthField;
@property (nonatomic, strong) IBOutlet NSTextField *defaultColorField, *topColorField, *bottomColorField;
@property (nonatomic, strong) IBOutlet NSTextField *leftColorField, *rightColorField;
@property (nonatomic, strong) IBOutlet NSColorWell *defaultColorWell, *topColorWell, *bottomColorWell;
@property (nonatomic, strong) IBOutlet NSColorWell *leftColorWell, *rightColorWell;
@end

@implementation RDLBordersEditor {
  RDLItem *_item;
  RDLEditingContext *_context;
  // _item is a blank text box for the selected empty cell, not yet in it.
  BOOL _placesItemInCell;
}

- (NSPopUpButton *)stylePopForEdge:(RDLBoxEdge)edge {
  switch (edge) {
  case RDLBoxEdgeTop:
    return _topStylePop;
  case RDLBoxEdgeBottom:
    return _bottomStylePop;
  case RDLBoxEdgeLeft:
    return _leftStylePop;
  case RDLBoxEdgeRight:
    return _rightStylePop;
  case RDLBoxEdgeUnspecified:
    break;
  }
  return _defaultStylePop;
}

- (NSTextField *)widthFieldForEdge:(RDLBoxEdge)edge {
  switch (edge) {
  case RDLBoxEdgeTop:
    return _topWidthField;
  case RDLBoxEdgeBottom:
    return _bottomWidthField;
  case RDLBoxEdgeLeft:
    return _leftWidthField;
  case RDLBoxEdgeRight:
    return _rightWidthField;
  case RDLBoxEdgeUnspecified:
    break;
  }
  return _defaultWidthField;
}

- (NSTextField *)colorFieldForEdge:(RDLBoxEdge)edge {
  switch (edge) {
  case RDLBoxEdgeTop:
    return _topColorField;
  case RDLBoxEdgeBottom:
    return _bottomColorField;
  case RDLBoxEdgeLeft:
    return _leftColorField;
  case RDLBoxEdgeRight:
    return _rightColorField;
  case RDLBoxEdgeUnspecified:
    break;
  }
  return _defaultColorField;
}

- (NSColorWell *)colorWellForEdge:(RDLBoxEdge)edge {
  switch (edge) {
  case RDLBoxEdgeTop:
    return _topColorWell;
  case RDLBoxEdgeBottom:
    return _bottomColorWell;
  case RDLBoxEdgeLeft:
    return _leftColorWell;
  case RDLBoxEdgeRight:
    return _rightColorWell;
  case RDLBoxEdgeUnspecified:
    break;
  }
  return _defaultColorWell;
}

- (void)colorWellPicked:(id)sender {
  for (NSUInteger i = 0; i < kRDLBorderRowCount; i++) {
    RDLBoxEdge edge = kRDLBorderRows[i];
    if ([self colorWellForEdge:edge] != sender)
      continue;
    [[self colorFieldForEdge:edge] setStringValue:RDLColorChosenInWell(sender)];
    return;
  }
}

// Straight from the model: -borderForEdge: answers the effective border, with the default applied.
- (RDLBorder *)statedBorderForEdge:(RDLBoxEdge)edge {
  return [_item valueForKeyPath:RDLBorderKeyPath(edge)];
}

// "Default" first: stating nothing differs from stating None.
- (void)fillStylePop:(NSPopUpButton *)pop forEdge:(RDLBoxEdge)edge {
  [pop removeAllItems];
  [pop addItemWithTitle:edge == RDLBoxEdgeUnspecified ? @"(not stated)" : @"(the default's)"];
  for (RDLBorderStyle style = RDLBorderStyleDefault; style <= RDLBorderStyleOutset; style++)
    [pop addItemWithTitle:RDLStringFromBorderStyle(style)];
}

- (void)fillRowForEdge:(RDLBoxEdge)edge {
  RDLBorder *stated = [self statedBorderForEdge:edge];
  NSPopUpButton *pop = [self stylePopForEdge:edge];
  [self fillStylePop:pop forEdge:edge];
  [pop selectItemAtIndex:stated.style == RDLBorderStyleUnspecified
                             ? 0
                             : stated.style - RDLBorderStyleDefault + 1];
  [[self widthFieldForEdge:edge] setStringValue:[stated.width stringValue] ?: @""];
  [[self colorFieldForEdge:edge] setStringValue:stated.color ?: @""];
  RDLShowColorInWell([self colorWellForEdge:edge], stated.color);
}

+ (instancetype)editorForItem:(RDLItem *)item context:(RDLEditingContext *)context {
  if (item == nil || context == nil)
    return nil;
  RDLBordersEditor *ed = [[self alloc] init];
  ed->_item = item;
  ed->_context = context;
  NSNib *nib = [[NSNib alloc] initWithNibNamed:@"RDLBordersEditor"
                                        bundle:RDLKitUIBundle()];
  if (![nib instantiateWithOwner:ed topLevelObjects:NULL])
    return nil;
  RDLOwnWindow(ed.window);
  [ed.window setTitle:[item.name length] ? [NSString stringWithFormat:@"Borders — %@", item.name]
                                         : @"Borders"];
  [ed.messageLabel
      setStringValue:@"A blank takes the default's. None is a style of its own: an edge set to it "
                     @"draws nothing, even where the default would have drawn something."];
  for (NSUInteger i = 0; i < kRDLBorderRowCount; i++)
    [ed fillRowForEdge:kRDLBorderRows[i]];
  return ed;
}

+ (instancetype)editorForSelectedEmptyCellInContext:(RDLEditingContext *)context {
  RDLTextbox *blank = [context blankTextboxForSelectedCell];
  RDLBordersEditor *ed = [self editorForItem:blank context:context];
  if (ed == nil)
    return nil;
  ed->_placesItemInCell = YES;
  [ed.window setTitle:@"Borders — Cell"];
  return ed;
}

+ (BOOL)runForSelectedEmptyCellInContext:(RDLEditingContext *)context {
  return [self runEditor:[self editorForSelectedEmptyCellInContext:context]];
}

+ (BOOL)runForItem:(RDLItem *)item context:(RDLEditingContext *)context {
  return [self runEditor:[self editorForItem:item context:context]];
}

+ (BOOL)runEditor:(RDLBordersEditor *)ed {
  if (ed == nil)
    return NO;
  NSModalResponse response = [NSApp runModalForWindow:ed.window];
  [ed.window orderOut:nil];
  return response == NSModalResponseOK;
}

- (RDLBorder *)borderForEdge:(RDLBoxEdge)edge {
  RDLBorder *b = [[RDLBorder alloc] init];
  NSInteger index = [[self stylePopForEdge:edge] indexOfSelectedItem];
  b.style = index <= 0 ? RDLBorderStyleUnspecified
                       : (RDLBorderStyle)(RDLBorderStyleDefault + index - 1);
  NSString *width =
      [[[self widthFieldForEdge:edge] stringValue] stringByTrimmingCharactersInSet:
                                                      [NSCharacterSet whitespaceCharacterSet]];
  b.width = [width length] ? [RDLLength lengthFromString:width] : nil;
  NSString *color =
      [[[self colorFieldForEdge:edge] stringValue] stringByTrimmingCharactersInSet:
                                                      [NSCharacterSet whitespaceCharacterSet]];
  b.color = [color length] ? color : nil;
  // Border expressions aren't edited here, so they are carried across.
  b.expressions = [self statedBorderForEdge:edge].expressions;
  return b;
}

- (BOOL)apply {
  // -commitEditing is NSEditor, which a plain object declares but doesn't answer; the window ends editing instead.
  [_window endEditingFor:nil];
  BOOL changed = NO;
  for (NSUInteger i = 0; i < kRDLBorderRowCount; i++)
    if (!RDLBordersEqual([self borderForEdge:kRDLBorderRows[i]],
                         [self statedBorderForEdge:kRDLBorderRows[i]]))
      changed = YES;
  if (!changed)
    return YES;

  [_context.editor beginGroup:@"Borders"];
  // The cell's blank text box goes in first, in the same undo group.
  if (_placesItemInCell && ![_context addItemToSelectedEmptyCell:_item]) {
    [_context.editor endGroup];
    return NO;
  }
  _placesItemInCell = NO;
  for (NSUInteger i = 0; i < kRDLBorderRowCount; i++) {
    RDLBoxEdge edge = kRDLBorderRows[i];
    RDLBorder *border = [self borderForEdge:edge];
    [_context.editor setValue:RDLBorderStatesNothing(border) ? nil : border
                   forKeyPath:RDLBorderKeyPath(edge)
                       ofItem:_item];
  }
  [_context.editor endGroup];
  return YES;
}

- (void)accept:(id)sender {
  (void)sender;
  if (![self apply]) {
    NSBeep();
    return;
  }
  [NSApp stopModalWithCode:NSModalResponseOK];
}

- (void)cancel:(id)sender {
  (void)sender;
  [NSApp stopModalWithCode:NSModalResponseCancel];
}

@end
