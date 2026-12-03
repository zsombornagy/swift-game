#pragma once
// The few functions of Windows and its C library that the game calls. scripts/build-windows.sh compiles against
// these instead of the real headers, and only that build sees this module: it is how the code knows that it is there.

float sinf(float);
float cosf(float);
float atan2f(float, float);
float powf(float, float);

void *malloc(__SIZE_TYPE__);
int putchar(int);
void exit(int) __attribute__((noreturn));

// Without `long`, which has 32 bits on Windows and 64 in the Swift that this is compiled with.
typedef unsigned short wide;
int CreateDirectoryW(const wide *path, void *security);
int MoveFileExW(const wide *from, const wide *to, unsigned flags);
const wide *GetCommandLineW(void);
wide **CommandLineToArgvW(const wide *line, int *count);
int AttachConsole(unsigned process);
void *GetStdHandle(unsigned which);
int WriteFile(void *file, const void *bytes, unsigned count, unsigned *written, void *overlapped);
unsigned char SystemFunction036(void *bytes, unsigned count);  // RtlGenRandom
