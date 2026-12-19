/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// What an item says for one instance: its expressions evaluated, its style resolved, its text and paragraphs.
#import "RDLLayoutEngine.h"
#import "RDLReport.h"
#import "RDLExpression.h"
#import <math.h>
#import "RDLTextAttributes.h"
#import "RDLMarkup.h"
#import "RDLCode.h"
#import "RDLParameterValues.h"
#import "RDLDataProvider.h"
#import "RDLLayoutInternal.h"

NSInteger RDLLeafCount(NSArray<RDLTablixMember *> *members) {
  return (NSInteger)[[RDLTablixMember leafMembersOf:members] count];
}

CGFloat RDLHeaderWidth(NSArray<RDLTablixMember *> *members) {
  CGFloat max = 0;
  for (RDLTablixMember *m in members) {
    CGFloat own = m.header.size;
    CGFloat child = [m.members count] ? RDLHeaderWidth(m.members) : 0;
    if (own + child > max)
      max = own + child;
  }
  return max;
}

// A literal naming a field ("Fields!Total.Value" without "=") still resolves against the row.
id RDLEvalRow(RDLValue *value, id row, RDLEvalScope *scope) {
  if (value == nil)
    return @"";
  NSString *source = [value source];
  if (![value isExpression]) {
    NSString *f = [value fieldRead];
    if (f && row) {
      id v = RDLRowValue(row, [scope.dataSet rowKeyForFieldNamed:f] ?: f);
      if (v != nil)
        return v;
    }
    return source;
  }
  if (scope)
    return [value evaluateInScope:[scope scopeBy:^(RDLEvalScope *in) { in.row = row; }]];
  // No scope means no dataset to map the name through: read the field by the name the expression gives.
  NSString *f = [value fieldRead];
  if (f && row) {
    id v = RDLRowValue(row, f);
    if (v != nil)
      return v;
  }
  return [source substringFromIndex:1];
}

NSString *RDLAsStr(id v) {
  if (v == nil || v == [NSNull null])
    return @"";
  return [v description];
}

// An expression with nothing to evaluate against stays visible, so a preview with no data shows it.
BOOL RDLIsHiddenExpr(RDLValue *hidden, RDLEvalScope *scope) {
  if (hidden == nil)
    return NO;
  if ([hidden isExpression])
    return scope ? [hidden evaluateBoolInScope:scope] : NO;
  return [hidden evaluateBoolInScope:nil];
}

// Style expressions are resolved per instance so backends only see constants; a fully static style is returned as is.
static RDLBorder *RDLResolveBorder(RDLBorder *b, RDLEvalScope *scope) {
  if (b == nil || b.expressions == nil || [b.expressions isEmpty])
    return b;
  RDLBorderExpressions *e = b.expressions;
  RDLBorder *r = [[RDLBorder alloc] init];
  r.style = e.style ? RDLBorderStyleFromString([e.style evaluateTextInScope:scope]) : b.style;
  r.width = e.width ? [RDLLength lengthFromString:[e.width evaluateTextInScope:scope]] : b.width;
  r.color = e.color ? [e.color evaluateTextInScope:scope] : b.color;
  return r;
}

static BOOL RDLBorderIsDynamic(RDLBorder *b) {
  return b.expressions != nil && ![b.expressions isEmpty];
}

// Borders carry their own expressions, so a style with none of its own may still need resolving.
static BOOL RDLStyleIsDynamic(RDLStyle *s) {
  if (s.expressions != nil && ![s.expressions isEmpty])
    return YES;
  return RDLBorderIsDynamic(s.border) || RDLBorderIsDynamic(s.borderLeft) ||
         RDLBorderIsDynamic(s.borderRight) || RDLBorderIsDynamic(s.borderTop) ||
         RDLBorderIsDynamic(s.borderBottom);
}

// Language may be an expression ("=User!Language"), so it is evaluated once the scope knows the reader and parameters; none means the machine's culture, per RDL.
void RDLApplyReportLanguage(RDLEvalScope *scope, RDLReport *report) {
  if ([scope.userLanguage length] == 0)
    scope.userLanguage = RDLHostLanguage();
  if ([scope.language length] == 0) {
    NSString *named = [report.language evaluateTextInScope:scope];
    scope.language = [named length] ? named : scope.userLanguage;
  }
}

// Decided from the evaluated value, not its formatted text; dates go left.
// Copied: RDLResolveStyle may return the item's own style object.
RDLStyle *RDLStyleResolvingGeneralAlign(RDLStyle *style, id value) {
  RDLTextAlign align = style ? style.textAlign : RDLTextAlignGeneral;
  if (align != RDLTextAlignGeneral && align != RDLTextAlignUnspecified)
    return style;
  RDLStyle *out = [RDLStyle styleByMerging:nil over:style ?: [RDLStyle defaultStyle]];
  BOOL numeric = RDLNumericTypeOfValue(value) != RDLNumericTypeUnspecified;
  out.textAlign = numeric ? RDLTextAlignRight : RDLTextAlignLeft;
  return out;
}

// In the scope's culture where the style names none.
RDLTextFormatting *RDLFormattingOf(RDLStyle *style, NSString *language) {
  RDLTextFormatting *formatting = [[RDLTextFormatting alloc] init];
  formatting.format = style.format;
  formatting.language = [style.language length] ? style.language : language;
  formatting.calendar = style.calendar;
  formatting.numeralLanguage = style.numeralLanguage;
  formatting.numeralVariant = style.numeralVariant;
  return formatting;
}

RDLStyle *RDLResolveStyle(RDLStyle *s, RDLEvalScope *scope) {
  if (s == nil || scope == nil || !RDLStyleIsDynamic(s))
    return s;
  RDLStyleExpressions *e = s.expressions;  // nil-safe: messages to nil yield nil
  RDLStyle *r = [[RDLStyle alloc] init];
  r.color = e.color ? [e.color evaluateTextInScope:scope] : s.color;
  r.backgroundColor =
      e.backgroundColor ? [e.backgroundColor evaluateTextInScope:scope] : s.backgroundColor;
  r.fontFamily = e.fontFamily ? [e.fontFamily evaluateTextInScope:scope] : s.fontFamily;
  r.fontSize = e.fontSize ? [RDLLength lengthFromString:[e.fontSize evaluateTextInScope:scope]]
                          : s.fontSize;
  r.format = e.format ? [e.format evaluateTextInScope:scope] : s.format;
  r.language = e.language ? [e.language evaluateTextInScope:scope] : s.language;
  r.calendar = e.calendar ? RDLCalendarFromString([e.calendar evaluateTextInScope:scope]) : s.calendar;
  r.numeralLanguage = e.numeralLanguage ? [e.numeralLanguage evaluateTextInScope:scope] : s.numeralLanguage;
  r.numeralVariant = e.numeralVariant ? [[e.numeralVariant evaluateTextInScope:scope] integerValue] : s.numeralVariant;
  r.fontWeight = e.fontWeight ? RDLFontWeightFromString([e.fontWeight evaluateTextInScope:scope])
                              : s.fontWeight;
  r.fontStyle =
      e.fontStyle ? RDLFontStyleFromString([e.fontStyle evaluateTextInScope:scope]) : s.fontStyle;
  r.textAlign =
      e.textAlign ? RDLTextAlignFromString([e.textAlign evaluateTextInScope:scope]) : s.textAlign;
  r.verticalAlign = e.verticalAlign
                        ? RDLVerticalAlignFromString([e.verticalAlign evaluateTextInScope:scope])
                        : s.verticalAlign;
  r.textDecoration =
      e.textDecoration ? RDLTextDecorationFromString([e.textDecoration evaluateTextInScope:scope])
                       : s.textDecoration;
  r.paddingLeft = e.paddingLeft
                      ? [RDLLength lengthFromString:[e.paddingLeft evaluateTextInScope:scope]]
                      : s.paddingLeft;
  r.paddingRight = e.paddingRight
                       ? [RDLLength lengthFromString:[e.paddingRight evaluateTextInScope:scope]]
                       : s.paddingRight;
  r.paddingTop = e.paddingTop
                     ? [RDLLength lengthFromString:[e.paddingTop evaluateTextInScope:scope]]
                     : s.paddingTop;
  r.paddingBottom = e.paddingBottom
                        ? [RDLLength lengthFromString:[e.paddingBottom evaluateTextInScope:scope]]
                        : s.paddingBottom;
  r.lineHeight = e.lineHeight ? [RDLLength lengthFromString:[e.lineHeight evaluateTextInScope:scope]]
                              : s.lineHeight;
  r.writingMode = e.writingMode
                      ? RDLWritingModeFromString([e.writingMode evaluateTextInScope:scope])
                      : s.writingMode;
  r.direction = e.direction ? RDLLayoutDirectionFromString([e.direction evaluateTextInScope:scope])
                            : s.direction;
  r.backgroundGradientType =
      e.backgroundGradientType
          ? RDLGradientTypeFromString([e.backgroundGradientType evaluateTextInScope:scope])
          : s.backgroundGradientType;
  r.backgroundGradientEndColor = e.backgroundGradientEndColor
                                     ? [e.backgroundGradientEndColor evaluateTextInScope:scope]
                                     : s.backgroundGradientEndColor;
  r.backgroundImage = s.backgroundImage;
  r.textEffect = e.textEffect ? RDLTextEffectFromString([e.textEffect evaluateTextInScope:scope])
                              : s.textEffect;
  r.shadowColor = e.shadowColor ? [e.shadowColor evaluateTextInScope:scope] : s.shadowColor;
  r.shadowOffset = e.shadowOffset
                       ? [RDLLength lengthFromString:[e.shadowOffset evaluateTextInScope:scope]]
                       : s.shadowOffset;
  r.unicodeBiDi = e.unicodeBiDi ? RDLUnicodeBiDiFromString([e.unicodeBiDi evaluateTextInScope:scope])
                                : s.unicodeBiDi;
  r.border = RDLResolveBorder(s.border, scope);
  r.borderLeft = RDLResolveBorder(s.borderLeft, scope);
  r.borderRight = RDLResolveBorder(s.borderRight, scope);
  r.borderTop = RDLResolveBorder(s.borderTop, scope);
  r.borderBottom = RDLResolveBorder(s.borderBottom, scope);
  return r;
}

// The unit is part of the value, so "0.5in" is half an inch.
CGFloat RDLPtToIn(RDLLength *length, CGFloat fallbackPt) {
  CGFloat pt = length ? [length points] : 0;
  if (pt <= 0)
    pt = fallbackPt;
  return pt / RDLPointsPerInch;
}

// nil when empty.
static NSString *RDLEvaluatedText(RDLValue *value, RDLEvalScope *scope) {
  NSString *text = value ? [value evaluateTextInScope:scope] : nil;
  return [text length] ? text : nil;
}

NSArray<RDLLaidOutParagraph *> *RDLEvaluatedParagraphs(RDLTextbox *tb, RDLStyle *style,
                                                       RDLEvalScope *scope, NSString **joined) {
  NSMutableArray<RDLLaidOutParagraph *> *spans = [NSMutableArray array];
  for (RDLParagraph *para in tb.paragraphs) {
    RDLLaidOutParagraph *outPara = [[RDLLaidOutParagraph alloc] init];
    outPara.style = RDLResolveStyle(para.style, scope);
    [outPara takeLayoutFrom:para];
    [spans addObject:outPara];
    // Markup may break the paragraph into several; later runs go on in the last, or on a new line if the markup ended a block.
    BOOL breakPending = NO;
    for (RDLTextRun *run in para.runs) {
      RDLLaidOutRun *outRun = [[RDLLaidOutRun alloc] init];
      RDLStyle *runStyle = RDLResolveStyle(run.style, scope);
      outRun.style = runStyle;
      outRun.text = [RDLExpression formatValue:[run.value evaluateInScope:scope]
                                     formatting:RDLFormattingOf([RDLStyle styleByMerging:runStyle over:style], scope.language)];
      outRun.label = RDLEvaluatedText(run.label, scope);
      outRun.toolTip = RDLEvaluatedText(run.toolTip, scope);
      outRun.hyperlink = RDLEvaluatedText(run.hyperlink, scope);
      if (run.markupType == RDLMarkupTypeHTML) {
        RDLLength *size = runStyle.fontSize ?: style.fontSize ?: [RDLStyle defaultStyle].fontSize;
        breakPending = [RDLMarkup appendMarkupOfRun:outRun
                                          paragraph:outPara
                                           fontSize:[size points]
                                       toParagraphs:spans];
        continue;
      }
      if (breakPending && [[spans lastObject].runs count]) {
        RDLLaidOutParagraph *next = [[RDLLaidOutParagraph alloc] init];
        next.style = outPara.style;
        [spans addObject:next];
      }
      breakPending = NO;
      [[spans lastObject].runs addObject:outRun];
    }
  }
  if (joined) {
    NSMutableArray<NSString *> *flat = [NSMutableArray array];
    for (RDLLaidOutParagraph *para in spans) {
      NSMutableString *paraText = [NSMutableString string];
      for (RDLLaidOutRun *run in para.runs)
        [paraText appendString:run.text ?: @""];
      [flat addObject:paraText];
    }
    *joined = [flat componentsJoinedByString:@"\n"];
  }
  return spans;
}
