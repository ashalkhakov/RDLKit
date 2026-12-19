#import "RDLRichTextCodec.h"
#import "RDLRichTextFormatter.h"

NSString * const RDLExpressionRunAttributeName = @"RDLExpressionRun";
// Unevaluable style expressions are shown as the base style, so they are carried on the text to survive the round trip.
static NSString *const RDLRunStyleExpressionsAttributeName = @"RDLRunStyleExpressions";
static NSString *const RDLParagraphStyleExpressionsAttributeName = @"RDLParagraphStyleExpressions";
// Run properties the editor can't show (Label, ToolTip, link, MarkupType).
static NSString *const RDLRunOwnPropertiesAttributeName = @"RDLRunOwnProperties";
#import "RDLKit.h"
#import "RDLCompatibility.h"

static BOOL RDLStyleIsEmpty(RDLStyle *s) {
  return ![s.fontFamily length] && s.fontSize == nil && s.fontWeight == RDLFontWeightUnspecified &&
         s.fontStyle == RDLFontStyleUnspecified && ![s.color length] && s.textDecoration == RDLTextDecorationUnspecified &&
         s.textAlign == RDLTextAlignUnspecified && [s.expressions isEmpty];
}

// Only what differs from the base; fonts compare against the resolved base so a substituted family isn't an override.
static RDLStyle *RDLSparseRunStyle(NSDictionary *attrs, RDLStyle *base) {
  RDLStyle *s = [[RDLStyle alloc] init];
  NSFont *baseFont = [RDLTextAttributes fontForStyle:base scale:1.0];
  NSFont *font = attrs[NSFontAttributeName] ?: baseFont;
  NSFontManager *fm = [NSFontManager sharedFontManager];
  NSFontTraitMask traits = [fm traitsOfFont:font];
  NSFontTraitMask baseTraits = [fm traitsOfFont:baseFont];
  BOOL bold = (traits & NSBoldFontMask) != 0;
  BOOL baseBold = (baseTraits & NSBoldFontMask) != 0 || base.fontWeight == RDLFontWeightBold;
  if (bold != baseBold)
    s.fontWeight = bold ? RDLFontWeightBold : RDLFontWeightNormal;
  BOOL italic = (traits & NSItalicFontMask) != 0;
  BOOL baseItalic =
      (baseTraits & NSItalicFontMask) != 0 || base.fontStyle == RDLFontStyleItalic;
  if (italic != baseItalic)
    s.fontStyle = italic ? RDLFontStyleItalic : RDLFontStyleNormal;
  NSString *family = [font familyName] ?: [font fontName];
  NSString *baseFamily = [baseFont familyName] ?: [baseFont fontName];
  if ([family length] && [baseFamily length] && ![family isEqualToString:baseFamily])
    s.fontFamily = family;
  if (fabs([font pointSize] - [baseFont pointSize]) > 0.01)
    s.fontSize = [RDLLength points:(double)[font pointSize]];
  NSColor *color = attrs[NSForegroundColorAttributeName];
  NSString *hex = color ? RDLHexFromColor(color) : nil;
  NSString *baseHex = [base.color length] ? [base.color lowercaseString] : @"#1a1916";
  if (hex && ![hex isEqualToString:baseHex])
    s.color = hex;
  BOOL under = [attrs[NSUnderlineStyleAttributeName] integerValue] != 0;
  BOOL strike = [attrs[NSStrikethroughStyleAttributeName] integerValue] != 0;
  RDLTextDecoration deco = under ? RDLTextDecorationUnderline
                                 : (strike ? RDLTextDecorationLineThrough : RDLTextDecorationNone);
  RDLTextDecoration baseDeco = base.textDecoration != RDLTextDecorationUnspecified
                                   ? base.textDecoration
                                   : RDLTextDecorationNone;
  if (deco != baseDeco)
    s.textDecoration = deco;
  return s;
}

static RDLTextAlign RDLAlignName(NSDictionary *attrs) {
  NSParagraphStyle *ps = attrs[NSParagraphStyleAttributeName];
  if (ps == nil)
    return RDLTextAlignUnspecified;
  return [RDLTextAttributes alignForTextAlignment:ps.alignment];
}

@interface RDLRichTextResult ()
@property (nonatomic, strong) RDLValue *value;
@property (nonatomic, strong) NSMutableArray<RDLParagraph *> *paragraphs;
@end
@implementation RDLRichTextResult
@end

BOOL RDLTextboxHoldsRichText(RDLTextbox *box) {
  if (![box isKindOfClass:[RDLTextbox class]])
    return NO;
  for (RDLParagraph *paragraph in box.paragraphs)
    for (RDLTextRun *run in paragraph.runs)
      if (run.value.isExpression || run.style != nil)
        return YES;
  return NO;
}

@implementation RDLRichTextCodec

+ (NSColor *)expressionTint {
  return [NSColor colorWithCalibratedRed:0.36 green:0.49 blue:0.72 alpha:0.18];
}

+ (NSAttributedString *)oneLineForItem:(RDLTextbox *)item {
  NSAttributedString *full = [self attributedStringForItem:item];
  NSMutableAttributedString *line = [full mutableCopy];
  // A visible mark between paragraphs; a silent join would read as one.
  for (NSInteger at = (NSInteger)[line length] - 1; at >= 0; at--) {
    unichar c = [[line string] characterAtIndex:(NSUInteger)at];
    if (c == '\n' || c == '\r')
      [line replaceCharactersInRange:NSMakeRange((NSUInteger)at, 1) withString:@" ¶ "];
  }
  NSRange all = NSMakeRange(0, [line length]);
  if (all.length == 0)
    return line;
  [line removeAttribute:NSBackgroundColorAttributeName range:all];
  RDLEnumerateAttribute(line, RDLExpressionRunAttributeName, all, ^(id value, NSRange range, BOOL *stop) {
    (void)stop;
    if (value)
      [line addAttribute:NSBackgroundColorAttributeName value:[self expressionTint] range:range];
  });
  return line;
}

+ (RDLRichTextResult *)resultForAttributedString:(NSAttributedString *)text
                                            item:(RDLTextbox *)item {
  NSMutableArray *paragraphs = nil;
  NSString *flat = nil;
  BOOL rich = [self convert:text forItem:item paragraphs:&paragraphs flattened:&flat];
  RDLRichTextResult *r = [[RDLRichTextResult alloc] init];
  r.value = rich ? nil : [RDLValue valueWithSource:flat];
  r.paragraphs = rich ? paragraphs : nil;
  return r;
}

+ (NSAttributedString *)attributedStringForItem:(RDLTextbox *)item {
  if ([item.paragraphs count] == 0) {
    // An expression value must arrive as an expression run, not literal text starting with "=".
    NSMutableAttributedString *plain =
        [[RDLTextAttributes attributedStringForText:item.value.source ?: @""
                                              style:item.style
                                              scale:1.0] mutableCopy];
    if (item.value.isExpression && [plain length])
      [plain addAttribute:RDLExpressionRunAttributeName
                    value:item.value.source
                    range:NSMakeRange(0, [plain length])];
    return plain;
  }
  NSMutableAttributedString *out =
      [[RDLTextAttributes attributedStringForParagraphs:[item paragraphsAsWritten]
                                             baseStyle:item.style
                                                 scale:1.0] mutableCopy];
  // Walks the paragraphs in the kit's order so the ranges line up.
  NSUInteger at = 0;
  BOOL first = YES;
  NSArray<NSString *> *markers = [RDLTextAttributes listMarkersForParagraphs:item.paragraphs];
  NSUInteger paraIndex = 0;
  for (RDLParagraph *para in item.paragraphs) {
    if (!first)
      at += 1;  // the newline the kit puts between paragraphs
    first = NO;
    NSUInteger paraStart = at;
    NSString *marker = markers[paraIndex++];
    if ([marker length])
      at += [marker length] + 1;  // the list marker and its tab
    for (RDLTextRun *run in para.runs) {
      NSUInteger length = [run.value.source length];
      if (length && run.value.isExpression && at + length <= [out length])
        [out addAttribute:RDLExpressionRunAttributeName
                    value:run.value.source
                    range:NSMakeRange(at, length)];
      if (length && [run hasOwnProperties] && at + length <= [out length]) {
        RDLTextRun *extras = [[RDLTextRun alloc] init];
        [extras takeOwnPropertiesFrom:run];
        [out addAttribute:RDLRunOwnPropertiesAttributeName
                    value:extras
                    range:NSMakeRange(at, length)];
      }
      if (length && run.style && ![run.style.expressions isEmpty] && at + length <= [out length])
        [out addAttribute:RDLRunStyleExpressionsAttributeName
                    value:run.style.expressions
                    range:NSMakeRange(at, length)];
      at += length;
    }
    NSUInteger end = MIN(para == [item.paragraphs lastObject] ? at : at + 1, [out length]);
    if (para.style && ![para.style.expressions isEmpty] && end > paraStart)
      [out addAttribute:RDLParagraphStyleExpressionsAttributeName
                  value:para.style.expressions
                  range:NSMakeRange(paraStart, end - paraStart)];
  }
  return out;
}

+ (NSAttributedString *)expressionRun:(NSString *)source baseStyle:(RDLStyle *)style {
  if ([source length] == 0)
    return [[NSAttributedString alloc] initWithString:@""];
  NSMutableDictionary *attrs =
      [[RDLTextAttributes attributesForStyle:style
                              paragraphAlign:RDLTextAlignUnspecified
                                       scale:1.0] mutableCopy];
  attrs[RDLExpressionRunAttributeName] = source;
  return [[NSAttributedString alloc] initWithString:source attributes:attrs];
}

+ (BOOL)attributedStringIsRich:(NSAttributedString *)text forItem:(RDLTextbox *)item {
  NSMutableArray *paragraphs = nil;
  return [self convert:text forItem:item paragraphs:&paragraphs flattened:NULL];
}

+ (void)applyAttributedString:(NSAttributedString *)text toItem:(RDLTextbox *)item {
  RDLRichTextResult *r = [self resultForAttributedString:text item:item];
  item.value = r.value;
  item.paragraphs = r.paragraphs;
}

+ (BOOL)convert:(NSAttributedString *)text
        forItem:(RDLTextbox *)item
     paragraphs:(NSMutableArray **)outParagraphs
      flattened:(NSString **)outFlat {
  RDLStyle *base = item.style;
  NSString *plain = [text string] ?: @"";
  NSMutableArray *paragraphs = [NSMutableArray array];
  NSMutableArray *flat = [NSMutableArray array];
  BOOL rich = NO;
  BOOL holdsExpression = NO;
  NSUInteger paraStart = 0;
  NSUInteger len = [plain length];
  while (paraStart <= len) {
    NSRange nl = [plain rangeOfString:@"\n"
                              options:0
                                range:NSMakeRange(paraStart, len - paraStart)];
    NSUInteger paraEnd = nl.location == NSNotFound ? len : nl.location;
    NSRange paraRange = NSMakeRange(paraStart, paraEnd - paraStart);
    RDLParagraph *para = [[RDLParagraph alloc] init];
    NSMutableString *paraText = [NSMutableString string];
    RDLTextAlign paraAlign = RDLTextAlignUnspecified;
    // Paragraph attributes include the ending newline, so an empty paragraph keeps them.
    NSUInteger probe = paraRange.length ? paraRange.location : paraEnd;
    RDLParagraphLayout *layout = probe < len ? [text attribute:RDLParagraphLayoutAttributeName
                                                 atIndex:probe
                                          effectiveRange:NULL]
                                       : nil;
    if ([layout isKindOfClass:[RDLParagraphLayout class]] && [layout hasOwnLayout]) {
      [para takeLayoutFrom:layout];
      rich = YES;
    }
    RDLStyleExpressions *paraExprs =
        probe < len ? [text attribute:RDLParagraphStyleExpressionsAttributeName
                              atIndex:probe
                       effectiveRange:NULL]
                    : nil;
    if ([paraExprs isKindOfClass:[RDLStyleExpressions class]] && ![paraExprs isEmpty]) {
      para.style = [[RDLStyle alloc] init];
      para.style.expressions = paraExprs;
      rich = YES;
    }
    NSUInteger loc = paraRange.location;
    while (loc < NSMaxRange(paraRange)) {
      NSRange eff;
      NSDictionary *attrs = [text attributesAtIndex:loc effectiveRange:&eff];
      NSRange runRange = NSIntersectionRange(eff, paraRange);
      RDLTextRun *run = [[RDLTextRun alloc] init];
      // The mark, not a leading "=", is what makes it an expression.
      NSString *expression = attrs[RDLExpressionRunAttributeName];
      NSString *written = [expression length] ? expression : [plain substringWithRange:runRange];
      // List markers are drawn, not typed.
      NSString *marker = attrs[RDLListMarkerAttributeName];
      if ([marker length] && ![expression length]) {
        NSString *typed = [written hasPrefix:marker] ? [written substringFromIndex:[marker length]]
                          : [marker hasPrefix:written] ? @""
                                                       : written;
        loc = NSMaxRange(runRange);
        if ([typed length] == 0)
          continue;
        written = typed;
      }
      run.value = [RDLValue valueWithSource:written];
      if (run.value.isExpression)
        holdsExpression = YES;
      RDLStyle *sparse = RDLSparseRunStyle(attrs, base);
      RDLTextRun *extras = attrs[RDLRunOwnPropertiesAttributeName];
      if ([extras isKindOfClass:[RDLTextRun class]] && [extras hasOwnProperties]) {
        [run takeOwnPropertiesFrom:extras];
        rich = YES;
      }
      RDLStyleExpressions *runExprs = attrs[RDLRunStyleExpressionsAttributeName];
      if ([runExprs isKindOfClass:[RDLStyleExpressions class]] && ![runExprs isEmpty])
        sparse.expressions = runExprs;
      if (!RDLStyleIsEmpty(sparse)) {
        run.style = sparse;
        rich = YES;
      }
      if (paraAlign == RDLTextAlignUnspecified)
        paraAlign = RDLAlignName(attrs);
      [para.runs addObject:run];
      [paraText appendString:written];
      loc = NSMaxRange(runRange);
    }
    if ([para.runs count] == 0)
      [para.runs addObject:[[RDLTextRun alloc] init]];
    // NSTextView reports Left for unaligned text, which General (the spec default) draws as left; not a rich change.
    RDLTextAlign baseAlign = base.textAlign;
    if (baseAlign == RDLTextAlignUnspecified || baseAlign == RDLTextAlignGeneral)
      baseAlign = RDLTextAlignLeft;
    if (paraAlign != RDLTextAlignUnspecified && paraAlign != baseAlign) {
      RDLStyle *ps = para.style ?: [[RDLStyle alloc] init];
      ps.textAlign = paraAlign;
      para.style = ps;
      rich = YES;
    }
    if ([para.runs count] > 1)
      rich = YES;
    [paragraphs addObject:para];
    [flat addObject:paraText];
    if (nl.location == NSNotFound)
      break;
    paraStart = NSMaxRange(nl);
    if (paraStart == len) { // trailing newline: a final empty paragraph
      RDLParagraph *last = [[RDLParagraph alloc] init];
      [last.runs addObject:[[RDLTextRun alloc] init]];
      [paragraphs addObject:last];
      [flat addObject:@""];
      break;
    }
  }
  // Multiple plain lines round-trip through `value`; only an expression among them needs Paragraphs.
  if ([paragraphs count] > 1 && holdsExpression)
    rich = YES;
  if (outParagraphs)
    *outParagraphs = paragraphs;
  if (outFlat)
    *outFlat = [flat componentsJoinedByString:@"\n"];
  return rich;
}

@end
