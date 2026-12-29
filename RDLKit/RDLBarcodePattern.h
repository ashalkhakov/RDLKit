/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
#import <Foundation/Foundation.h>
#import "RDLCompatibility.h"

/* Exported when built for Windows (its GNUmakefile), imported elsewhere. */
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

// The CustomReportItem types drawn as codes, by the names Majorsilence Reporting gives them.
typedef NS_ENUM(NSInteger, RDLBarcodeSymbology) {
  RDLBarcodeSymbologyUnspecified = 0,
  RDLBarcodeSymbologyQRCode,   // "QrCode"
  RDLBarcodeSymbologyCode128,  // "BarCode128"
};
RDLKIT_EXPORT RDLBarcodeSymbology RDLBarcodeSymbologyFromString(NSString *s);
RDLKIT_EXPORT NSString *RDLStringFromBarcodeSymbology(RDLBarcodeSymbology symbology);

// A text as the dark and light modules of a code, its quiet zone included; no AppKit.
@interface RDLBarcodePattern : NSObject
// nil when the symbology cannot say the text: too long for a QR code, or not ASCII for a Code 128.
+ (instancetype)patternOfText:(NSString *)text symbology:(RDLBarcodeSymbology)symbology;
@property (nonatomic, readonly) NSInteger columns;
// 1 for a bar code, whose bars are as tall as the box.
@property (nonatomic, readonly) NSInteger rows;
- (BOOL)isDarkAtColumn:(NSInteger)column row:(NSInteger)row;
// The dark parts, one rectangle for each run along a row, as large as the box holds and centred in it, y downwards.
// Given the dots a unit of the box has, a module is a whole number of dots and begins on one, so that a printer
// neither blurs an edge nor makes one bar wider than the next. 0 for none; no snapping either where not even a dot
// a module fits.
- (NSArray<NSValue *> *)rectsInBox:(NSRect)box dotsPerUnit:(CGFloat)dots;
@end
