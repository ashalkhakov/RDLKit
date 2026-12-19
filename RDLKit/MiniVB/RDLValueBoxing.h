/* Copyright (c) 2026 the RDLKit contributors. LGPL 2.1. */
// Boxing and unboxing values as the expression language holds them.
#import <Foundation/Foundation.h>
#import "RDLNumber.h"

// Exported where built for Windows, imported elsewhere.
#ifndef RDLKIT_EXPORT
#define RDLKIT_EXPORT FOUNDATION_EXPORT
#endif

RDLKIT_EXPORT BOOL RDLIsNothing(id v);
RDLKIT_EXPORT id RDLOutOfCollection(id v);
RDLKIT_EXPORT double RDLNum(id v);
RDLKIT_EXPORT BOOL RDLNumericLikeValue(id v);
RDLKIT_EXPORT BOOL RDLNumericLike(id v);
RDLKIT_EXPORT id RDLYes(BOOL b);
RDLKIT_EXPORT RDLNumber *RDLShort(int16_t v);
RDLKIT_EXPORT RDLNumber *RDLInt(int32_t v);
RDLKIT_EXPORT RDLNumber *RDLLong(int64_t v);
RDLKIT_EXPORT RDLNumber *RDLDouble(double v);
