/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import "RDLParameterGridView.h"
#import "RDLKit.h"

static const CGFloat kRDLParameterCellWidth = 160;
static const CGFloat kRDLParameterCellHeight = 24;
static const CGFloat kRDLParameterCellInset = 6;

// gridColor all but vanishes in dark mode; GNUstep may not have separatorColor.
static NSColor *RDLCellLineColor(void) {
  SEL separator = NSSelectorFromString(@"separatorColor");
  return [NSColor respondsToSelector:separator] ? [NSColor performSelector:separator] : [NSColor gridColor];
}

@implementation RDLParameterGridView {
  // While a drag lasts: where it started and the cell under the pointer.
  NSString *_dragged;
  NSUInteger _dropColumn, _dropRow;
}

- (instancetype)initWithFrame:(NSRect)frame {
  self = [super initWithFrame:frame];
  if (self)
    [self forgetSelection];
  return self;
}

- (instancetype)initWithCoder:(NSCoder *)coder {
  self = [super initWithCoder:coder];
  if (self)
    [self forgetSelection];
  return self;
}

- (void)forgetSelection {
  _selectedColumn = NSNotFound;
  _selectedRow = NSNotFound;
  _dropColumn = NSNotFound;
  _dropRow = NSNotFound;
}

- (BOOL)isFlipped {
  return YES;
}

- (BOOL)acceptsFirstResponder {
  return YES;
}

- (void)setLayout:(RDLParameterLayout *)layout {
  _layout = [layout copy];
  if (_selectedColumn != NSNotFound &&
      (_selectedColumn >= _layout.numberOfColumns || _selectedRow >= _layout.numberOfRows)) {
    _selectedColumn = NSNotFound;
    _selectedRow = NSNotFound;
  }
  [self setFrameSize:NSMakeSize(kRDLParameterCellWidth * (CGFloat)_layout.numberOfColumns, [self fittingHeight])];
  [self setNeedsDisplay:YES];
}

- (void)setHiddenNames:(NSSet<NSString *> *)names {
  _hiddenNames = [names copy];
  [self setNeedsDisplay:YES];
}

- (CGFloat)fittingHeight {
  return kRDLParameterCellHeight * (CGFloat)MAX(_layout.numberOfRows, (NSUInteger)1);
}

- (void)selectColumn:(NSUInteger)column row:(NSUInteger)row {
  _selectedColumn = column;
  _selectedRow = row;
  [self setNeedsDisplay:YES];
}

- (NSString *)selectedParameterName {
  if (_selectedColumn == NSNotFound)
    return nil;
  return [_layout parameterNameAtColumn:_selectedColumn row:_selectedRow];
}

- (NSRect)rectOfColumn:(NSUInteger)column row:(NSUInteger)row {
  return NSMakeRect(kRDLParameterCellWidth * (CGFloat)column, kRDLParameterCellHeight * (CGFloat)row,
                    kRDLParameterCellWidth, kRDLParameterCellHeight);
}

- (BOOL)getColumn:(NSUInteger *)column row:(NSUInteger *)row atPoint:(NSPoint)point {
  if (point.x < 0 || point.y < 0)
    return NO;
  NSUInteger c = (NSUInteger)(point.x / kRDLParameterCellWidth), r = (NSUInteger)(point.y / kRDLParameterCellHeight);
  if (c >= _layout.numberOfColumns || r >= _layout.numberOfRows)
    return NO;
  *column = c;
  *row = r;
  return YES;
}

#pragma mark - Drawing

- (void)drawRect:(NSRect)dirty {
  RDL_UNUSED(dirty);
  [[NSColor controlBackgroundColor] setFill];
  NSRectFill([self bounds]);
  NSDictionary *plain = @{ NSFontAttributeName : [NSFont systemFontOfSize:[NSFont smallSystemFontSize]],
                           NSForegroundColorAttributeName : [NSColor controlTextColor] };
  NSDictionary *dimmed = @{ NSFontAttributeName : [NSFont systemFontOfSize:[NSFont smallSystemFontSize]],
                            NSForegroundColorAttributeName : [NSColor disabledControlTextColor] };
  for (NSUInteger row = 0; row < _layout.numberOfRows; row++)
    for (NSUInteger column = 0; column < _layout.numberOfColumns; column++) {
      NSRect cell = [self rectOfColumn:column row:row];
      BOOL selected = column == _selectedColumn && row == _selectedRow;
      BOOL target = column == _dropColumn && row == _dropRow;
      if (selected || target) {
        [(target ? [NSColor keyboardFocusIndicatorColor] : [NSColor selectedControlColor]) setFill];
        NSRectFill(NSInsetRect(cell, 1, 1));
      }
      [RDLCellLineColor() set];
      NSFrameRect(cell);
      NSString *name = [_layout parameterNameAtColumn:column row:row];
      if (name == nil)
        continue;
      NSRect text = NSInsetRect(cell, kRDLParameterCellInset, 0);
      NSDictionary *attributes = [_hiddenNames containsObject:name] ? dimmed : plain;
      NSSize size = [name sizeWithAttributes:attributes];
      text.origin.y += (NSHeight(text) - size.height) / 2;
      text.size.height = size.height;
      [name drawInRect:text withAttributes:attributes];
    }
}

#pragma mark - Choosing and dragging

- (void)mouseDown:(NSEvent *)event {
  NSUInteger column, row;
  NSPoint at = [self convertPoint:[event locationInWindow] fromView:nil];
  [[self window] makeFirstResponder:self];
  if (![self getColumn:&column row:&row atPoint:at])
    return;
  [self selectColumn:column row:row];
  [_delegate parameterGridDidChangeSelection:self];
  if ([event clickCount] == 2) {
    [_delegate parameterGridDidDoubleClick:self];
    return;
  }
  _dragged = [self selectedParameterName];
}

- (void)mouseDragged:(NSEvent *)event {
  if (_dragged == nil)
    return;
  NSUInteger column, row;
  NSPoint at = [self convertPoint:[event locationInWindow] fromView:nil];
  if (![self getColumn:&column row:&row atPoint:at] || [_layout parameterNameAtColumn:column row:row] != nil) {
    column = NSNotFound;
    row = NSNotFound;
  }
  if (column != _dropColumn || row != _dropRow) {
    _dropColumn = column;
    _dropRow = row;
    [self setNeedsDisplay:YES];
  }
}

- (void)mouseUp:(NSEvent *)event {
  RDL_UNUSED(event);
  NSString *dragged = _dragged;
  NSUInteger column = _dropColumn, row = _dropRow;
  _dragged = nil;
  _dropColumn = NSNotFound;
  _dropRow = NSNotFound;
  [self setNeedsDisplay:YES];
  if (dragged && column != NSNotFound) {
    [self selectColumn:column row:row];
    [_delegate parameterGrid:self moveParameterNamed:dragged toColumn:column row:row];
  }
}

// The menu acts on the cell it was opened over.
- (NSMenu *)menuForEvent:(NSEvent *)event {
  NSUInteger column, row;
  NSPoint at = [self convertPoint:[event locationInWindow] fromView:nil];
  if ([self getColumn:&column row:&row atPoint:at]) {
    [self selectColumn:column row:row];
    [_delegate parameterGridDidChangeSelection:self];
  }
  return [self menu];
}

@end
