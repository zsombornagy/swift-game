#pragma once
// We never touch SIMD through SDL, and these headers slow the importer down.
#define SDL_DISABLE_ARM_NEON_H 1
#define SDL_DISABLE_IMMINTRIN_H 1
#if __has_include(<SDL.h>)
#include <SDL.h>
#else
#include <SDL2/SDL.h>
#endif
