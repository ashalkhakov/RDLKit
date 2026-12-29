/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// A picture in a printer's own dots, each printed or not.
#import <Foundation/Foundation.h>

@interface RDLDotBitmap : NSObject
// `drawing` draws in a flipped context measured in points from the page's top left, on a white or a black ground.
// Shades are scattered as dots (a photograph, a chart) or, for text, cut at the middle. nil when the area is empty.
+ (instancetype)bitmapOfColumns:(NSRange)columns
                           rows:(NSRange)rows
                    dotsPerInch:(CGFloat)dotsPerInch
                    blackGround:(BOOL)blackGround
                         shades:(BOOL)shades
                        drawing:(void (^)(void))drawing;
@property (nonatomic, readonly) NSUInteger width, height;
- (BOOL)isDarkAtColumn:(NSUInteger)column row:(NSUInteger)row;
// The smallest part holding every dark dot; nil when there is none. `column` and `row` are where it began.
- (RDLDotBitmap *)trimmedToColumn:(NSUInteger *)column row:(NSUInteger *)row;
// A ^GFA command, run-length coded as ZPL II's alternative data compression scheme has it.
- (NSString *)ZPLGraphicField;
@end
