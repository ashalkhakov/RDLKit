/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// The units a report's lengths are written in, each said once, as so many to
// the inch -- the kit's own unit: every position and size is held in inches,
// and these are the only conversions out of and into them. A number that is
// one of these belongs here, not at the place that needs it.
#import <Foundation/Foundation.h>

// What AppKit draws in, and PDF: a point is 1/72 inch.
static const double RDLPointsPerInch = 72.0;
// A pica, which RDL's own length unit is.
static const double RDLPointsPerPica = 12.0;
static const double RDLCentimetersPerInch = 2.54;
static const double RDLMillimetersPerInch = 25.4;
// A CSS pixel is 1/96 inch; so is a pixel of an image that states no
// resolution, as .NET (and so SSRS) reads it.
static const double RDLPixelsPerInch = 96.0;
// Word measures in twips (a twentieth of a point) and DrawingML in EMUs.
static const double RDLTwipsPerInch = 1440.0;
static const double RDLEMUsPerInch = 914400.0;
