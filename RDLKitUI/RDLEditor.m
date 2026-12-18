#import "RDLEditorInternal.h"
#import "RDLTablixStructure.h"
#import "RDLEditor.h"
#import "RDLItemFactory.h"
#import "RDLPlainTextEdit.h"
#import "RDLSortEditor.h"
#import "RDLVariablesEditor.h"
#import "RDLChange.h"
#import "RDLKit.h"
#import "RDLDocument.h"
#import "RDLRichTextCodec.h"

NSString *const kRDLEditActionName = @"Edit Report";

BOOL RDLValuesEqual(id a, id b) {
  if (a == b)
    return YES;
  if (a == nil || b == nil)
    return NO;
  return [a isEqual:b];
}

// Depth-first search for the mutable array holding `target`.
NSMutableArray *RDLContainerIn(NSMutableArray *items, RDLItem *target) {
  for (RDLItem *it in items) {
    if (it == target)
      return items;
    if ([it.childItems count]) {
      NSMutableArray *found = RDLContainerIn([(RDLRectangle *)it items], target);
      if (found)
        return found;
    }
  }
  return nil;
}

@interface RDLEditor (RDLRenaming)
- (void)replaceValueAtSite:(RDLReferenceSite *)site with:(id)value;
@end

// The class's methods are in four files: this one has the undo plumbing,
// property edits, rich text and the whole report, and RDLEditorData.m,
// RDLEditorArrange.m and RDLEditorStructure.m the rest, as categories.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wincomplete-implementation"
@implementation RDLEditor

- (instancetype)initWithDocument:(RDLDocument *)document {
  self = [super init];
  if (self) {
    _document = document;
    _groupRegistered = [NSMutableSet set];
  }
  return self;
}

+ (CGFloat)gridStep {
  return 0.05;
}

+ (CGFloat)snap:(CGFloat)value {
  CGFloat g = [self gridStep];
  return round(value / g) * g;
}

#pragma mark - Undo plumbing

- (NSUndoManager *)undo {
  return _document.undoManager;
}

// -prepareWithInvocationTarget: is typed id, which makes selectors that other
// classes also declare (-removeItem:) ambiguous. Type the proxy.
- (RDLEditor *)undoProxy {
  if (_groupDepth > 0 && !_groupOpened) {
    _groupOpened = YES;
    [[self undo] beginUndoGrouping];
    if ([_groupName length])
      [[self undo] setActionName:_groupName];
  }
  return (RDLEditor *)[[self undo] prepareWithInvocationTarget:self];
}

- (void)beginGroup:(NSString *)actionName {
  _groupDepth += 1;
  if (_groupDepth == 1) {
    [_groupRegistered removeAllObjects];
    _groupOpened = NO;
    _groupName = nil;
  }
  if ([actionName length]) {
    _groupName = actionName;
    if (_groupOpened)
      [[self undo] setActionName:actionName];
  }
}

- (void)endGroup {
  if (_groupDepth == 0)
    return;
  _groupDepth -= 1;
  if (_groupDepth == 0) {
    if (_groupOpened)
      [[self undo] endUndoGrouping];
    _groupOpened = NO;
    _groupName = nil;
    [_groupRegistered removeAllObjects];
  }
}

// Whether an open group has already recorded an inverse for this token, without
// claiming it: what a caller checks before paying for an inverse it may not need.
- (BOOL)hasRegisteredInverseFor:(id)object token:(NSString *)token {
  return _groupDepth > 0 &&
         [_groupRegistered containsObject:[NSString stringWithFormat:@"%p|%@", object, token]];
}

// NO when an open group has already recorded an inverse for this token, in
// which case the caller must skip registration (but still apply the change).
- (BOOL)shouldRegisterInverseFor:(id)object token:(NSString *)token {
  if (_groupDepth == 0)
    return YES;
  NSString *key = [NSString stringWithFormat:@"%p|%@", object, token];
  if ([_groupRegistered containsObject:key])
    return NO;
  [_groupRegistered addObject:key];
  return YES;
}

- (void)noteChange:(RDLChange *)change {
  if (_coalescingDepth > 0) {
    // The last one stands: a burst of nudges is one item moving, and what a
    // pane wants to know is where it ended up.
    _heldChange = change;
    return;
  }
  [_document noteChange:change];
}

- (void)beginCoalescingChanges {
  _coalescingDepth += 1;
}

- (void)endCoalescingChanges {
  if (_coalescingDepth == 0)
    return;
  _coalescingDepth -= 1;
  if (_coalescingDepth > 0)
    return;
  RDLChange *held = _heldChange;
  _heldChange = nil;
  if (held != nil)
    [_document noteChange:held];
}

#pragma mark - Property edits

// Each public mutation opens its own group, so one call is one undo step even
// with no run loop spinning. A caller-opened group (a drag, a composite edit)
// simply nests inside, collapsing the whole gesture into one step.

- (void)setValue:(id)value forKeyPath:(NSString *)keyPath ofItem:(RDLItem *)item {
  if (item == nil || [keyPath length] == 0)
    return;
  id old = [item valueForKeyPath:keyPath];
  if (RDLValuesEqual(old, value))
    return;
  [self beginGroup:kRDLEditActionName];
  if ([self shouldRegisterInverseFor:item token:keyPath])
    [[self undoProxy] setValue:old forKeyPath:keyPath ofItem:item];
  [item setValue:value forKeyPath:keyPath];
  [self endGroup];
  [self noteChange:[RDLChange itemChange:item keys:@[ keyPath ] bandKey:nil]];
}

- (void)setValue:(id)value forKeyPath:(NSString *)keyPath ofBandWithKey:(NSString *)bandKey {
  RDLBand *band = [_document.report bandWithKey:bandKey];
  if (band == nil || [keyPath length] == 0)
    return;
  id old = [band valueForKeyPath:keyPath];
  if (RDLValuesEqual(old, value))
    return;
  [self beginGroup:kRDLEditActionName];
  if ([self shouldRegisterInverseFor:band token:keyPath])
    [[self undoProxy] setValue:old forKeyPath:keyPath ofBandWithKey:bandKey];
  [band setValue:value forKeyPath:keyPath];
  [self endGroup];
  [self noteChange:[RDLChange bandChange:bandKey keys:@[ keyPath ]]];
}

- (void)setBackgroundColor:(NSString *)color ofBandWithKey:(NSString *)bandKey {
  RDLBand *band = [_document.report bandWithKey:bandKey];
  if (band == nil)
    return;
  [self beginGroup:@"Band Background"];
  if (band.style == nil)
    [self setValue:[[RDLStyle alloc] init] forKeyPath:@"style" ofBandWithKey:bandKey];
  [self setValue:[color length] ? color : nil forKeyPath:@"style.backgroundColor" ofBandWithKey:bandKey];
  [self endGroup];
}

- (BOOL)removePageSectionWithKey:(NSString *)bandKey {
  RDLBand *band = [_document.report bandWithKey:bandKey];
  if (band == nil || [bandKey isEqualToString:@"body"])
    return NO;
  if (band.height <= 0 && [band.items count] == 0)
    return NO;
  [self beginGroup:@"Delete"];
  for (RDLItem *item in [band.items copy])
    [self removeItem:item];
  [self setValue:@(0) forKeyPath:@"height" ofBandWithKey:bandKey];
  [self endGroup];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeStructure]];
  return YES;
}

- (void)setReportValue:(id)value forKeyPath:(NSString *)keyPath {
  RDLReport *report = _document.report;
  if (report == nil || [keyPath length] == 0)
    return;
  id old = [report valueForKeyPath:keyPath];
  if (RDLValuesEqual(old, value))
    return;
  [self beginGroup:kRDLEditActionName];
  if ([self shouldRegisterInverseFor:report token:keyPath])
    [[self undoProxy] setReportValue:old forKeyPath:keyPath];
  [report setValue:value forKeyPath:keyPath];
  [self endGroup];
  [self noteChange:[RDLChange reportChange:@[ keyPath ]]];
}

// Depth-first, because a data region may sit inside a Rectangle.
void RDLRenameDataSetInItems(NSArray *items, NSString *from, NSString *to) {
  for (RDLItem *it in items) {
    if ([it respondsToSelector:@selector(dataSetName)] &&
        [[it valueForKey:@"dataSetName"] isEqualToString:from])
      [it setValue:to forKey:@"dataSetName"];
    if ([it.childItems count])
      RDLRenameDataSetInItems(it.childItems, from, to);
  }
}

#pragma mark - Rich text

- (void)setPlainValue:(NSString *)value ofItem:(RDLItem *)item {
  if (item == nil)
    return;
  NSString *typed = value ?: @"";
  NSString *current = [item valueForKeyPath:@"value"] ?: @"";
  // Unchanged text is not an edit, so the runs stay.
  if ([typed isEqualToString:current])
    return;
  // Changed text changes the runs it falls in and no others; only when it
  // cannot be carried into them does the text box become plain.
  NSArray<RDLParagraph *> *paragraphs =
      [item isKindOfClass:[RDLTextbox class]] ? [(RDLTextbox *)item paragraphs] : nil;
  NSMutableArray<RDLParagraph *> *edited =
      [paragraphs count] ? RDLParagraphsEditedAsText(paragraphs, current, typed) : nil;
  [self beginGroup:@"Edit Text"];
  [self setValue:typed forKeyPath:@"value" ofItem:item];
  [self setValue:edited forKeyPath:@"paragraphs" ofItem:item];
  [self endGroup];
}

- (void)setAttributedString:(NSAttributedString *)text ofItem:(RDLItem *)item {
  if (item == nil)
    return;
  RDLRichTextResult *r =
      [RDLRichTextCodec resultForAttributedString:text item:(RDLTextbox *)item];
  [self beginGroup:@"Edit Text"];
  [self setValue:r.text forKeyPath:@"value" ofItem:item];
  [self setValue:r.paragraphs forKeyPath:@"paragraphs" ofItem:item];
  [self endGroup];
}

#pragma mark - The whole report

- (BOOL)replaceReportWithSource:(NSString *)source error:(NSError **)error {
  RDLReport *parsed = [RDLParser reportFromXMLString:source ?: @"" error:error];
  if (parsed == nil)
    return NO;
  // Written back out to compare, because the text is one of many ways to write
  // the same report -- reformatting it, or typing an attribute in another
  // order, is not an edit and should not land on the undo stack.
  NSString *before = [_document XMLString];
  if ([[RDLWriter XMLStringFromReport:parsed] isEqualToString:before ?: @""])
    return YES;
  [self takeReport:parsed undoingTo:before action:@"Edit Source"];
  return YES;
}

// Undo of a replaced report is another replacement, from the text the report
// was written as before it. A report is a graph rather than a value, so there
// is nothing smaller to record here: the whole of it changed.
- (void)restoreReportFromSource:(NSString *)source {
  RDLReport *parsed = [RDLParser reportFromXMLString:source ?: @"" error:NULL];
  if (parsed == nil)
    return;
  [self takeReport:parsed undoingTo:[_document XMLString] action:nil];
}

- (void)takeReport:(RDLReport *)report undoingTo:(NSString *)before action:(NSString *)action {
  [self beginGroup:action];
  [[self undoProxy] restoreReportFromSource:before];
  [self endGroup];
  [_document takeReport:report];
  [self noteChange:[RDLChange changeWithScope:RDLChangeScopeReport]];
}

#pragma mark - Item transfer

+ (NSString *)XMLStringForItem:(RDLItem *)item {
  if (item == nil)
    return nil;
  RDLReport *carrier = [RDLReport emptyReportNamed:@"RDLClipboard"];
  [carrier.body.items addObject:item];
  NSString *xml = [RDLWriter XMLStringFromReport:carrier];
  [carrier.body.items removeAllObjects];
  return xml;
}

+ (RDLItem *)itemFromXMLString:(NSString *)xml {
  if ([xml length] == 0)
    return nil;
  RDLReport *carrier = [RDLParser reportFromXMLString:xml error:NULL];
  return [carrier.body.items firstObject];
}

@end
#pragma clang diagnostic pop
