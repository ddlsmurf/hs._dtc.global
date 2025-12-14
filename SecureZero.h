#import <stddef.h>

#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wunsafe-buffer-usage"
#pragma clang diagnostic ignored "-Watomic-implicit-seq-cst"

static inline void secureZero(void *ptr, size_t length) {
  if (ptr == NULL || length == 0) {
    return;
  }

  volatile unsigned char *p = (volatile unsigned char *)ptr;
  while (length--) {
    *p++ = 0;
  }

  __sync_synchronize();
}

#pragma clang diagnostic pop
