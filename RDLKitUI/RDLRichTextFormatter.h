#import <AppKit/AppKit.h>

// Exported when RDLKitUI is built for Windows, imported elsewhere.
#ifndef RDLKITUI_EXPORT
#define RDLKITUI_EXPORT FOUNDATION_EXPORT
#endif

// The rich-text editor's formatting, headless; offers only what RDLRichTextCodec can store.

typedef NS_ENUM(NSInteger, RDLRichTextTrait) {
  RDLRichTextTraitBold,
  RDLRichTextTraitItalic,
  RDLRichTextTraitUnderline,
  RDLRichTextTraitStrikethrough,
};

// Mixed: a selection spanning both bold and unbold text.
typedef NS_ENUM(NSInteger, RDLTriState) {
  RDLTriStateOff = 0,
  RDLTriStateOn,
  RDLTriStateMixed,
};

@interface RDLRichTextState : NSObject
@property (nonatomic, assign) RDLTriState bold, italic, underline, strikethrough;
@property (nonatomic, copy) NSString *fontFamily;  // nil when the run varies
@property (nonatomic, assign) CGFloat fontSize;    // 0 when the run varies
@property (nonatomic, strong) NSColor *color;      // nil when the run varies
@property (nonatomic, assign) NSTextAlignment alignment;
@property (nonatomic, assign) BOOL alignmentMixed;
@end

// -enumerateAttribute:inRange:options:usingBlock: is not declared in GNUstep's Foundation.
RDLKITUI_EXPORT void RDLEnumerateAttribute(NSAttributedString *text, NSString *name,
                                             NSRange range,
                                             void (^block)(id value, NSRange r, BOOL *stop));

@interface RDLRichTextFormatter : NSObject

// An empty range reads from `typing`.
+ (RDLRichTextState *)stateOfText:(NSAttributedString *)text
                             range:(NSRange)range
                  typingAttributes:(NSDictionary *)typing;

// Each returns the typing attributes to replace `typing`; with an empty range only those change.
+ (NSDictionary *)setTrait:(RDLRichTextTrait)trait
                        on:(BOOL)on
                    inText:(NSMutableAttributedString *)text
                     range:(NSRange)range
          typingAttributes:(NSDictionary *)typing;

+ (NSDictionary *)setFontFamily:(NSString *)family
                         inText:(NSMutableAttributedString *)text
                          range:(NSRange)range
               typingAttributes:(NSDictionary *)typing;

+ (NSDictionary *)setFontSize:(CGFloat)size
                       inText:(NSMutableAttributedString *)text
                        range:(NSRange)range
             typingAttributes:(NSDictionary *)typing;

+ (NSDictionary *)setColor:(NSColor *)color
                    inText:(NSMutableAttributedString *)text
                     range:(NSRange)range
          typingAttributes:(NSDictionary *)typing;

// Applies to every paragraph the range touches; no typing-attribute effect for an empty range.
+ (NSDictionary *)setAlignment:(NSTextAlignment)alignment
                        inText:(NSMutableAttributedString *)text
                         range:(NSRange)range
              typingAttributes:(NSDictionary *)typing;

+ (NSRange)paragraphRangeIn:(NSAttributedString *)text forRange:(NSRange)range;

+ (NSArray<NSNumber *> *)standardFontSizes;
@end
