#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
typedef struct { char text[32]; uint32_t fg, bg, bold; } NativeCell;
void *cc_saver_create(void);
void cc_saver_destroy(void *engine);
void cc_saver_set_lock_layout(void *engine, bool locked);
bool cc_saver_set_agents_json(void *engine, const uint8_t *bytes, size_t count);
bool cc_saver_frame(void *engine, uint16_t cols, uint16_t rows, uint16_t cw, uint16_t ch, double dt);
const NativeCell *cc_saver_cells(void *engine, size_t *count);
typedef void (*LayerCallback)(void *, uint16_t, uint16_t, uint16_t, uint16_t, size_t, size_t, const uint8_t *);
void cc_saver_layers(void *context, LayerCallback callback);
