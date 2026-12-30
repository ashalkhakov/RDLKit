#import <Foundation/Foundation.h>
@class RDLLaidOutPage;

// Render pipeline sink: layout produces pages of elements, a backend paints them.
@protocol RDLBackend <NSObject>
@property (nonatomic, readonly) NSString *name;
@property (nonatomic, readonly) NSString *pathExtension;
- (NSData *)renderPages:(NSArray<RDLLaidOutPage *> *)pages title:(NSString *)title;
@end

@interface RDLPDFBackend : NSObject <RDLBackend>
@end

@interface RDLHTMLBackend : NSObject <RDLBackend>
+ (NSString *)HTMLStringForPages:(NSArray<RDLLaidOutPage *> *)pages title:(NSString *)title;
@end

// ZPL II for a Zebra label printer, a label a page: text, rules and codes as the printer's own fields, the rest as
// graphics. A label is black and white, so a fill is one or the other and any colour of text or rule prints.
@interface RDLZPLBackend : NSObject <RDLBackend>
// The printer's, 203 unless told: 152, 203, 300 or 600.
@property (nonatomic, assign) CGFloat dotsPerInch;
// The printer's font for a report's: @{ @"Arial" : @"E:ARIAL.TTF", @"Arial Bold" : @"E:ARIALBD.TTF" }, or a resident
// font's letter. Such text is always sent as text. A family with none is set in font 0, which is bold and upright;
// what that cannot say (an italic, a script it lacks) is sent as a graphic in the report's own font.
@property (nonatomic, copy) NSDictionary<NSString *, NSString *> *printerFonts;
// All text as graphics, in the report's fonts: looks as the PDF does, in more bytes.
@property (nonatomic, assign) BOOL textAsGraphics;
+ (NSString *)ZPLStringForPages:(NSArray<RDLLaidOutPage *> *)pages;
@end
