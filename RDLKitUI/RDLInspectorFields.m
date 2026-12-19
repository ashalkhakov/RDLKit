#import "RDLInspectorFields.h"
#import "RDLDocument.h"
#import "RDLEditor.h"
#import "RDLKit.h"
#import "RDLCompatibility.h"

NSString *RDLWordsOfName(NSString *name) {
  NSMutableString *words = [NSMutableString string];
  NSCharacterSet *upper = [NSCharacterSet uppercaseLetterCharacterSet];
  for (NSUInteger i = 0; i < [name length]; i++) {
    NSString *letter = [name substringWithRange:NSMakeRange(i, 1)];
    if (i > 0 && [upper characterIsMember:[name characterAtIndex:i]]) {
      [words appendString:@" "];
      letter = [letter lowercaseString];
    }
    [words appendString:letter];
  }
  return words;
}

void RDLShowColorInWell(NSColorWell *well, NSString *color) {
  // Nothing stated, Transparent or an expression: the well shows white and the field says what is there.
  BOOL showable = [color length] && ![RDLExpr isExpressionSource:color] && !RDLColorIsTransparent(color);
  [well setColor:showable ? RDLColorFromHex(color) : [NSColor whiteColor]];
}

NSString *RDLColorChosenInWell(NSColorWell *well) {
  return RDLHexFromColor([well color]);
}

@implementation RDLFieldBinding
@end

// style.color -> style.expressions.color.
static NSString *RDLExpressionKeyPath(NSString *keyPath) {
  NSRange dot = [keyPath rangeOfString:@"." options:NSBackwardsSearch];
  if (dot.location == NSNotFound)
    return [@"expressions." stringByAppendingString:keyPath];
  return [NSString stringWithFormat:@"%@.expressions.%@",
                                    [keyPath substringToIndex:dot.location],
                                    [keyPath substringFromIndex:NSMaxRange(dot)]];
}

@implementation RDLFieldBindings {
  NSMutableArray<RDLFieldBinding *> *_bindings;
}

- (instancetype)init {
  self = [super init];
  if (self)
    _bindings = [NSMutableArray array];
  return self;
}

- (void)bind:(NSControl *)control
     keyPath:(NSString *)keyPath
       scope:(RDLFieldScope)scope
        kind:(RDLFieldKind)kind {
  [self bind:control keyPath:keyPath scope:scope kind:kind values:nil placeholder:nil];
}

- (void)bind:(NSControl *)control
     keyPath:(NSString *)keyPath
       scope:(RDLFieldScope)scope
        kind:(RDLFieldKind)kind
      values:(NSArray *)values
 placeholder:(NSString *)placeholder {
  if (control == nil || [keyPath length] == 0)
    return;
  RDLFieldBinding *b = [[RDLFieldBinding alloc] init];
  b.control = control;
  b.keyPath = keyPath;
  b.scope = scope;
  b.kind = kind;
  b.values = values;
  b.placeholder = placeholder;
  [_bindings addObject:b];
}

- (id)targetForBinding:(RDLFieldBinding *)b
                  item:(RDLItem *)item
                  band:(RDLBand *)band
                report:(RDLReport *)report {
  switch (b.scope) {
    case RDLFieldScopeItem:
      return item;
    case RDLFieldScopeBand:
      return band;
    case RDLFieldScopeReport:
      return report;
  }
  return nil;
}

#pragma mark - Model -> UI

// -valueForKey: raises for an undefined key, and the exception unwound through whoever posted the change.
static BOOL RDLCanReadKeyPath(id target, NSString *keyPath) {
  id probe = target;
  for (NSString *key in [keyPath componentsSeparatedByString:@"."]) {
    if (probe == nil)
      return NO;
    if (![probe respondsToSelector:NSSelectorFromString(key)])
      return NO;
    probe = [probe valueForKey:key];
  }
  return YES;
}

// Unlike RDLCanReadKeyPath, asks whether the item's kind declares each step, whether or not it holds a value yet.
static BOOL RDLKeyPathIsDeclared(id target, NSString *keyPath) {
  id probe = target;
  for (NSString *key in [keyPath componentsSeparatedByString:@"."]) {
    if (probe == nil)
      return YES;
    if (![probe respondsToSelector:NSSelectorFromString(key)])
      return NO;
    probe = [probe valueForKey:key];
  }
  return YES;
}

// A fixed list rather than a generic walk, so a mistyped path can't create model objects.
static void RDLEnsureKeyPathIsWritable(RDLItem *item, NSString *keyPath) {
  if ([keyPath hasPrefix:@"style.border."] && item.style.border == nil)
    item.style.border = [[RDLBorder alloc] init];
}

- (void)fillFromItem:(RDLItem *)item band:(RDLBand *)band report:(RDLReport *)report {
  for (RDLFieldBinding *b in _bindings)
    [self fill:b fromItem:item band:band report:report];
}

// Also used after a write, to bring along the controls showing the same property.
- (void)fill:(RDLFieldBinding *)b fromItem:(RDLItem *)item band:(RDLBand *)band report:(RDLReport *)report {
  {
    id target = [self targetForBinding:b item:item band:band report:report];
    if (target == nil)
      return;
    if (!RDLCanReadKeyPath(target, b.keyPath))
      return;
    id value = [target valueForKeyPath:b.keyPath];
    switch (b.kind) {
      case RDLFieldKindText: {
        NSString *s = [value isKindOfClass:[NSString class]] ? value : nil;
        [(NSTextField *)b.control setStringValue:[s length] ? s : (b.placeholder ?: @"")];
        break;
      }
      case RDLFieldKindNumber:
        // Stored in inches, shown in the report's unit.
        [(NSTextField *)b.control
            setStringValue:[NSString stringWithFormat:@"%.3f",
                                     RDLUnitsFromInches([value doubleValue], report.unit)]];
        break;
      case RDLFieldKindInteger:
        [(NSTextField *)b.control setStringValue:[NSString stringWithFormat:@"%ld", (long)[value integerValue]]];
        break;
      case RDLFieldKindLength: {
        RDLLength *len = [value isKindOfClass:[RDLLength class]] ? value : nil;
        [(NSTextField *)b.control
            setStringValue:len ? [len stringValue] : (b.placeholder ?: @"")];
        break;
      }
      case RDLFieldKindPopUpTitle: {
        NSPopUpButton *pop = (NSPopUpButton *)b.control;
        NSString *s = [value isKindOfClass:[NSString class]] ? value : nil;
        if ([s length] && [pop itemWithTitle:s])
          [pop selectItemWithTitle:s];
        else
          [pop selectItemAtIndex:0];
        break;
      }
      case RDLFieldKindTextOrExpression: {
        RDLExpr *expr = nil;
        @try {
          expr = [target valueForKeyPath:RDLExpressionKeyPath(b.keyPath)];
        } @catch (NSException *e) {
          expr = nil;
        }
        if (expr != nil)
          [(NSTextField *)b.control setStringValue:[expr source] ?: @""];
        else {
          NSString *literal = [value isKindOfClass:[NSString class]] ? value : nil;
          [(NSTextField *)b.control setStringValue:literal ?: (b.placeholder ?: @"")];
        }
        break;
      }
      case RDLFieldKindLengthOrExpression: {
        RDLExpr *expr = [target valueForKeyPath:RDLExpressionKeyPath(b.keyPath)];
        if (expr != nil) {
          [(NSTextField *)b.control setStringValue:[expr source] ?: @""];
        } else {
          RDLLength *len = [value isKindOfClass:[RDLLength class]] ? value : nil;
          [(NSTextField *)b.control
              setStringValue:len ? [len stringValue] : (b.placeholder ?: @"")];
        }
        break;
      }
      case RDLFieldKindValue: {
        RDLValue *v = [value isKindOfClass:[RDLValue class]] ? value : nil;
        NSString *src = [v source];
        [(NSTextField *)b.control setStringValue:[src length] ? src : (b.placeholder ?: @"")];
        break;
      }
      case RDLFieldKindColor: {
        RDLShowColorInWell((NSColorWell *)b.control,
                           [value isKindOfClass:[NSString class]] ? value : nil);
        break;
      }
      case RDLFieldKindCheck: {
        NSUInteger on = [b.values count] > 1 ? 1 : NSNotFound;
        NSUInteger index = [b.values indexOfObject:(value ?: [NSNull null])];
        [(NSButton *)b.control setState:index == on && on != NSNotFound ? NSOnState : NSOffState];
        break;
      }
      case RDLFieldKindPopUpIndex: {
        NSPopUpButton *pop = (NSPopUpButton *)b.control;
        NSUInteger index = [b.values indexOfObject:(value ?: [NSNull null])];
        [pop selectItemAtIndex:index == NSNotFound ? 0 : (NSInteger)index];
        break;
      }
    }
  }
}

#pragma mark - UI -> model

- (void)bringAlongControlsSharing:(RDLFieldBinding *)applied
                             item:(RDLItem *)item
                             band:(RDLBand *)band
                           report:(RDLReport *)report {
  for (RDLFieldBinding *other in _bindings) {
    if (other == applied || other.control == applied.control || other.scope != applied.scope)
      continue;
    if (![other.keyPath isEqualToString:applied.keyPath])
      continue;
    [self fill:other fromItem:item band:band report:report];
  }
}

- (BOOL)applyControl:(id)control
              editor:(RDLEditor *)editor
                item:(RDLItem *)item
             bandKey:(NSString *)bandKey {
  RDLBand *band = [bandKey length] ? [editor.document.report bandWithKey:bandKey] : nil;
  for (RDLFieldBinding *b in _bindings) {
    if (b.control != control)
      continue;
    // Asked of the item's kind: a line with no border yet still has somewhere to put one.
    if (b.scope == RDLFieldScopeItem && item != nil && !RDLKeyPathIsDeclared(item, b.keyPath))
      continue;
    if (b.scope == RDLFieldScopeItem && item != nil)
      RDLEnsureKeyPathIsWritable(item, b.keyPath);
    id value = nil;
    switch (b.kind) {
      case RDLFieldKindText: {
        NSString *s = [(NSTextField *)b.control stringValue];
        // Clearing a field removes the property rather than storing "".
        value = [s length] ? s : nil;
        break;
      }
      case RDLFieldKindNumber:
        value = @(RDLInchesFromUnits([[(NSTextField *)b.control stringValue] doubleValue],
                                     editor.document.report.unit));
        break;
      case RDLFieldKindInteger:
        value = @(MAX([[(NSTextField *)b.control stringValue] integerValue], (NSInteger)0));
        break;
      case RDLFieldKindLength:
        // Clearing the field removes the measurement rather than storing zero.
        value = [RDLLength lengthFromString:[(NSTextField *)b.control stringValue]];
        break;
      case RDLFieldKindPopUpTitle:
        value = [(NSPopUpButton *)b.control titleOfSelectedItem];
        break;
      case RDLFieldKindTextOrExpression: {
        NSString *text = [(NSTextField *)b.control stringValue];
        NSString *exprPath = RDLExpressionKeyPath(b.keyPath);
        BOOL isExpression = [RDLExpr isExpressionSource:text];
        // Both written, one to nil, or the old literal would resurrect when the expression is cleared.
        id expr = isExpression ? [RDLExpr expressionWithSource:text] : nil;
        // One undo step for the expression and the literal.
        [editor beginGroup:nil];
        // One undo step for the expression and the literal.
        [editor beginGroup:nil];
        switch (b.scope) {
          case RDLFieldScopeItem:
            if (item) {
              [editor setValue:expr forKeyPath:exprPath ofItem:item];
              [editor setValue:isExpression ? nil : ([text length] ? text : nil)
                    forKeyPath:b.keyPath
                        ofItem:item];
            }
            break;
          case RDLFieldScopeBand:
            if ([bandKey length]) {
              [editor setValue:expr forKeyPath:exprPath ofBandWithKey:bandKey];
              [editor setValue:isExpression ? nil : ([text length] ? text : nil)
                    forKeyPath:b.keyPath
                 ofBandWithKey:bandKey];
            }
            break;
          case RDLFieldScopeReport:
            [editor setReportValue:expr forKeyPath:exprPath];
            [editor setReportValue:isExpression ? nil : ([text length] ? text : nil)
                        forKeyPath:b.keyPath];
            break;
        }
        [editor endGroup];
        [editor endGroup];
        [self bringAlongControlsSharing:b item:item band:band report:editor.document.report];
        return YES;
      }
      case RDLFieldKindLengthOrExpression: {
        NSString *text = [(NSTextField *)b.control stringValue];
        NSString *exprPath = RDLExpressionKeyPath(b.keyPath);
        BOOL isExpression = [RDLExpr isExpressionSource:text];
        id expr = isExpression ? [RDLExpr expressionWithSource:text] : nil;
        // Clearing the field removes the measurement rather than storing zero.
        id length = isExpression ? nil : [RDLLength lengthFromString:text];
        switch (b.scope) {
          case RDLFieldScopeItem:
            if (item) {
              [editor setValue:expr forKeyPath:exprPath ofItem:item];
              [editor setValue:length forKeyPath:b.keyPath ofItem:item];
            }
            break;
          case RDLFieldScopeBand:
            if ([bandKey length]) {
              [editor setValue:expr forKeyPath:exprPath ofBandWithKey:bandKey];
              [editor setValue:length forKeyPath:b.keyPath ofBandWithKey:bandKey];
            }
            break;
          case RDLFieldScopeReport:
            [editor setReportValue:expr forKeyPath:exprPath];
            [editor setReportValue:length forKeyPath:b.keyPath];
            break;
        }
        [self bringAlongControlsSharing:b item:item band:band report:editor.document.report];
        return YES;
      }
      case RDLFieldKindValue: {
        // No Language differs from an empty Language.
        value = [RDLValue valueWithSource:[(NSTextField *)b.control stringValue]];
        break;
      }
      case RDLFieldKindColor:
        value = RDLColorChosenInWell((NSColorWell *)b.control);
        break;
      case RDLFieldKindCheck: {
        NSUInteger i = [(NSButton *)b.control state] == NSOnState ? 1 : 0;
        if (i >= [b.values count])
          return YES;
        value = b.values[i];
        if (value == [NSNull null])
          value = nil;
        break;
      }
      case RDLFieldKindPopUpIndex: {
        NSInteger i = [(NSPopUpButton *)b.control indexOfSelectedItem];
        if (i < 0 || i >= (NSInteger)[b.values count])
          return YES;
        value = b.values[(NSUInteger)i];
        if (value == [NSNull null])
          value = nil;
        break;
      }
    }
    switch (b.scope) {
      case RDLFieldScopeItem:
        if (item)
          [editor setValue:value forKeyPath:b.keyPath ofItem:item];
        break;
      case RDLFieldScopeBand:
        if ([bandKey length])
          [editor setValue:value forKeyPath:b.keyPath ofBandWithKey:bandKey];
        break;
      case RDLFieldScopeReport:
        [editor setReportValue:value forKeyPath:b.keyPath];
        break;
    }
    [self bringAlongControlsSharing:b item:item band:band report:editor.document.report];
    return YES;
  }
  return NO;
}

@end
