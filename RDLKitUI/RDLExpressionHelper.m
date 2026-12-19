#import "RDLExpressionHelper.h"
#import <ctype.h>

NSArray<NSString *> *RDLExpressionFunctionNames(void) {
  static NSArray *names;
  if (names == nil) {
    NSMutableOrderedSet<NSString *> *all = [NSMutableOrderedSet orderedSet];
    for (RDLFunctionInfo *function in [RDLExpressionCatalog functions])
      if ([function.name length])
        [all addObject:function.name];
    [all addObjectsFromArray:@[ @"True", @"False", @"Nothing", @"And", @"AndAlso", @"Or", @"OrElse", @"Not",
                                @"Xor", @"Like", @"Is", @"IsNot", @"Mod" ]];
    names = [all array];
  }
  return names;
}

static NSArray<NSString *> *RDLGlobalsMembers(void) {
  return @[
    @"PageNumber", @"TotalPages", @"OverallPageNumber", @"OverallTotalPages",
    @"PageName", @"ExecutionTime", @"ReportName"
  ];
}

static NSArray<NSString *> *RDLUserMembers(void) {
  return @[ @"UserID", @"Language" ];
}

static void RDLCollectGroupVariables(NSArray<RDLTablixMember *> *members, NSMutableOrderedSet<NSString *> *into) {
  for (RDLTablixMember *member in members) {
    for (RDLVariable *variable in member.variables)
      if ([variable.name length])
        [into addObject:variable.name];
    RDLCollectGroupVariables(member.members, into);
  }
}

@implementation RDLExpressionScope

+ (instancetype)scopeWithFieldNames:(NSArray<NSString *> *)fieldNames
                     parameterNames:(NSArray<NSString *> *)parameterNames {
  RDLExpressionScope *s = [[RDLExpressionScope alloc] init];
  s->_fieldNames = [fieldNames copy] ?: @[];
  s->_parameterNames = [parameterNames copy] ?: @[];
  s.reportItemNames = @[];
  s.variableNames = @[];
  s.codeFunctionNames = @[];
  return s;
}

+ (instancetype)scopeForItem:(RDLItem *)item inReport:(RDLReport *)report {
  NSString *dataSetName = [item isKindOfClass:[RDLDataRegion class]] ? [(RDLDataRegion *)item dataSetName] : nil;
  return [self scopeWithReport:report dataSetName:dataSetName];
}

+ (instancetype)scopeWithReport:(RDLReport *)report dataSetName:(NSString *)dataSetName {
  RDLDataSet *ds = [report dataSetNamed:dataSetName];
  // Falls back to the report's first dataset.
  if (ds == nil)
    ds = report.dataSets.firstObject;
  NSMutableArray *fields = [NSMutableArray array];
  for (id f in ds.fields) {
    if ([f isKindOfClass:[RDLField class]]) {
      if ([((RDLField *)f).name length])
        [fields addObject:((RDLField *)f).name];
    } else if (f != nil) {
      [fields addObject:[f description]];
    }
  }
  NSMutableArray *params = [NSMutableArray array];
  for (RDLParameter *p in report.parameters) {
    if ([p.name length])
      [params addObject:p.name];
  }
  RDLExpressionScope *scope = [self scopeWithFieldNames:fields parameterNames:params];
  NSMutableOrderedSet<NSString *> *items = [NSMutableOrderedSet orderedSet];
  for (RDLItem *item in [report allItemsIncludingNested])
    if ([item isKindOfClass:[RDLTextbox class]] && [item.name length])
      [items addObject:item.name];
  scope.reportItemNames = [items array];
  // Includes every group's variables.
  NSMutableOrderedSet<NSString *> *variables = [NSMutableOrderedSet orderedSet];
  for (RDLVariable *variable in report.variables)
    if ([variable.name length])
      [variables addObject:variable.name];
  for (RDLItem *item in [report allItemsIncludingNested])
    if ([item isKindOfClass:[RDLTablix class]])
      for (RDLTablixHierarchy *hierarchy in @[ [(RDLTablix *)item rowHierarchy] ?: [NSNull null],
                                                [(RDLTablix *)item columnHierarchy] ?: [NSNull null] ])
        if ([hierarchy isKindOfClass:[RDLTablixHierarchy class]])
          RDLCollectGroupVariables(hierarchy.members, variables);
  scope.variableNames = [variables array];
  scope.codeFunctionNames = [report codeFunctionNames];
  return scope;
}

@end

// nil when the caret is not after a `!` accessor.
static NSString *RDLCollectionBefore(NSString *text, NSUInteger loc) {
  if (loc == 0 || loc > [text length] || [text characterAtIndex:loc - 1] != '!')
    return nil;
  NSInteger start = (NSInteger)loc - 2;
  while (start >= 0) {
    unichar c = [text characterAtIndex:(NSUInteger)start];
    if (!isalnum(c) && c != '_')
      break;
    start--;
  }
  return [text substringWithRange:NSMakeRange((NSUInteger)start + 1,
                                              loc - 1 - (NSUInteger)start - 1)];
}

NSArray<NSString *> *RDLExpressionCompletions(NSString *text, NSRange charRange,
                                              RDLExpressionScope *scope) {
  if (text == nil)
    return @[];
  NSString *partial = charRange.location + charRange.length <= [text length]
                          ? [text substringWithRange:charRange]
                          : @"";
  // The expression field editor's range covers the whole `Coll!member`, so completions carry the prefix.
  NSRange bang = [partial rangeOfString:@"!" options:NSBackwardsSearch];
  NSString *replacePrefix = @"";
  if (bang.location != NSNotFound) {
    replacePrefix = [partial substringToIndex:NSMaxRange(bang)];
    partial = [partial substringFromIndex:NSMaxRange(bang)];
    charRange = NSMakeRange(charRange.location + NSMaxRange(bang), [partial length]);
  }
  NSRange codeDot = [partial rangeOfString:@"Code." options:NSCaseInsensitiveSearch | NSAnchoredSearch];
  if (codeDot.location == 0) {
    NSString *member = [partial substringFromIndex:NSMaxRange(codeDot)];
    NSMutableArray *calls = [NSMutableArray array];
    for (NSString *function in scope.codeFunctionNames)
      if ([member length] == 0 ||
          [function rangeOfString:member options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == 0)
        [calls addObject:[NSString stringWithFormat:@"%@Code.%@(", replacePrefix, function]];
    return calls;
  }
  NSString *coll = RDLCollectionBefore(text, charRange.location);
  NSArray *pool;
  BOOL memberContext = YES;
  if ([coll isEqualToString:@"ReportItems"] || [coll isEqualToString:@"Variables"]) {
    NSMutableArray *m = [NSMutableArray array];
    for (NSString *name in [coll isEqualToString:@"ReportItems"] ? scope.reportItemNames : scope.variableNames)
      [m addObject:[name stringByAppendingString:@".Value"]];
    pool = m;
  } else if ([coll isEqualToString:@"Fields"]) {
    NSMutableArray *m = [NSMutableArray array];
    for (NSString *f in scope.fieldNames)
      [m addObject:[f stringByAppendingString:@".Value"]];
    pool = m;
  } else if ([coll isEqualToString:@"Parameters"]) {
    NSMutableArray *m = [NSMutableArray array];
    for (NSString *p in scope.parameterNames)
      [m addObject:[p stringByAppendingString:@".Value"]];
    pool = m;
  } else if ([coll isEqualToString:@"Globals"]) {
    pool = RDLGlobalsMembers();
  } else if ([coll isEqualToString:@"User"]) {
    pool = RDLUserMembers();
  } else {
    memberContext = NO;
    NSMutableArray *m =
        [NSMutableArray arrayWithObjects:@"Fields!", @"Parameters!", @"Globals!", @"User!", @"ReportItems!",
                                         @"Variables!", nil];
    if ([scope.codeFunctionNames count])
      [m addObject:@"Code."];
    [m addObjectsFromArray:RDLExpressionFunctionNames()];
    pool = m;
  }
  NSMutableArray *out = [NSMutableArray array];
  for (NSString *cand in pool) {
    if ([partial length] == 0 ||
        [cand rangeOfString:partial
                    options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == 0)
      [out addObject:cand];
  }
  // An empty partial word lists everything, useful only right after `!`.
  if (!memberContext && [partial length] == 0)
    return @[];
  if ([replacePrefix length]) {
    NSMutableArray *prefixed = [NSMutableArray arrayWithCapacity:[out count]];
    for (NSString *cand in out)
      [prefixed addObject:[replacePrefix stringByAppendingString:cand]];
    return prefixed;
  }
  return out;
}

BOOL RDLShouldAutoComplete(NSString *text, NSRange selectedRange) {
  if (![text hasPrefix:@"="])
    return NO;
  NSUInteger loc = selectedRange.location;
  if (loc == 0 || loc > [text length])
    return NO;
  if ([text characterAtIndex:loc - 1] == '!')
    return YES;
  NSUInteger wordStart = loc;
  while (wordStart > 0) {
    unichar c = [text characterAtIndex:wordStart - 1];
    if (!isalnum(c) && c != '_' && c != '.')
      break;
    wordStart--;
  }
  if ([[text substringWithRange:NSMakeRange(wordStart, loc - wordStart)]
          rangeOfString:@"Code." options:NSCaseInsensitiveSearch | NSAnchoredSearch].location == 0)
    return YES;
  NSInteger i = (NSInteger)loc - 1;
  while (i >= 0) {
    unichar c = [text characterAtIndex:(NSUInteger)i];
    if (c == '!')
      return YES;
    if (!isalnum(c) && c != '_' && c != '.')
      break;
    i--;
  }
  return NO;
}

NSRange RDLExpressionCompletionRange(NSString *text, NSUInteger caret) {
  if (![text hasPrefix:@"="] || caret > [text length])
    return NSMakeRange(NSNotFound, 0);
  NSInteger start = (NSInteger)caret - 1;
  while (start >= 0) {
    unichar c = [text characterAtIndex:(NSUInteger)start];
    if (!isalnum(c) && c != '_' && c != '.')
      break;
    start--;
  }
  // So the range is never empty right after the `!`.
  if (start >= 0 && [text characterAtIndex:(NSUInteger)start] == '!') {
    start--;
    while (start >= 0) {
      unichar c = [text characterAtIndex:(NSUInteger)start];
      if (!isalnum(c) && c != '_')
        break;
      start--;
    }
  }
  NSUInteger loc = (NSUInteger)(start + 1);
  if (loc >= caret)
    return NSMakeRange(NSNotFound, 0);
  return NSMakeRange(loc, caret - loc);
}

BOOL RDLIsTypingEvent(void) {
  NSEvent *ev = [NSApp currentEvent];
  if (ev == nil || [ev type] != NSKeyDown)
    return NO;
  NSString *chars = [ev characters];
  if ([chars length] == 0)
    return NO;
  unichar c = [chars characterAtIndex:0];
  if (c == 0x7f || c == '\b' || c == 27) // delete, backspace, escape
    return NO;
  if (c >= 0xF700 && c <= 0xF8FF) // function/arrow keys
    return NO;
  return YES;
}

@implementation RDLExpressionFieldEditor {
  NSUndoManager *_typingUndoManager;
}

// Never the window's (see the header): that one belongs to the document.
- (NSUndoManager *)undoManager {
  if (_typingUndoManager == nil)
    _typingUndoManager = [[NSUndoManager alloc] init];
  return _typingUndoManager;
}

- (void)resetTypingUndo {
  [_typingUndoManager removeAllActions];
}

// AppKit ends the list on any unused key with the completion chosen, giving =Fields!Name.Value.Value when typed through; keep what was typed.
- (void)insertCompletion:(NSString *)word
     forPartialWordRange:(NSRange)charRange
                movement:(NSInteger)movement
                 isFinal:(BOOL)flag {
  NSEvent *event = [NSApp currentEvent];
  NSString *key = [event type] == NSKeyDown ? [event charactersIgnoringModifiers] : nil;
  unichar c = [key length] ? [key characterAtIndex:0] : 0;
  BOOL taking = movement == NSReturnTextMovement || movement == NSTabTextMovement || key == nil ||
                c == '\r' || c == '\t' || c == 3 || c == NSRightArrowFunctionKey;
  if (flag && !taking && NSMaxRange(charRange) <= [[self string] length])
    word = [[self string] substringWithRange:charRange];
  [super insertCompletion:word forPartialWordRange:charRange movement:movement isFinal:flag];
}

- (NSRange)rangeForUserCompletion {
  NSRange r = RDLExpressionCompletionRange([self string], [self selectedRange].location);
  if (r.location != NSNotFound)
    return r;
  return [super rangeForUserCompletion];
}

@end
