/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Conversions into and out of inches, the kit's unit for every position and size.
#import <Foundation/Foundation.h>

static const double RDLPointsPerInch = 72.0;
// RDL's own length unit.
static const double RDLPointsPerPica = 12.0;
static const double RDLCentimetersPerInch = 2.54;
static const double RDLMillimetersPerInch = 25.4;
// Also an image's pixel when it states no resolution, as .NET (and so SSRS) reads it.
static const double RDLPixelsPerInch = 96.0;
// Word measures in twips and DrawingML in EMUs.
static const double RDLTwipsPerInch = 1440.0;
static const double RDLEMUsPerInch = 914400.0;
