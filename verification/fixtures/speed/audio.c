#include "raudio.c"

void start_voice(Sound sound)
{
    PlaySound(sound);
}

int open_output(unsigned rate)
{
    AUDIO.System.device.sampleRate = rate;
    AUDIO.System.device.playback.channels = 2;
    AUDIO.System.device.playback.format = ma_format_f32;
    AUDIO.System.device.playback.internalPeriodSizeInFrames = 512;
    return ma_mutex_init(&AUDIO.System.lock) == MA_SUCCESS;
}

void mix_output(float *samples, unsigned frames)
{
    OnSendAudioDataToDevice(&AUDIO.System.device, samples, NULL, frames);
}

void close_output(void)
{
    ma_mutex_uninit(&AUDIO.System.lock);
    RL_FREE(AUDIO.System.pcmBuffer);
    AUDIO.System.pcmBuffer = NULL;
    AUDIO.System.pcmBufferSize = 0;
}
