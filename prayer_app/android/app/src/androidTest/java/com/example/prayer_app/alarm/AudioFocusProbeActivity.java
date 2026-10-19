package com.example.prayer_app.alarm;

import android.app.Activity;
import android.content.Intent;
import android.media.AudioAttributes;
import android.media.AudioFocusRequest;
import android.media.AudioManager;
import android.media.MediaPlayer;
import android.media.RingtoneManager;
import android.os.Bundle;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

/** A separate app UID that competes with the alarm in disposable emulator users. */
public class AudioFocusProbeActivity extends Activity {
    private AudioFocusRequest focus;
    private MediaPlayer player;

    @Override public void onCreate(Bundle state) { super.onCreate(state); play(getIntent()); }
    @Override public void onNewIntent(Intent intent) { super.onNewIntent(intent); play(intent); }

    private void play(Intent intent) {
        stop();
        AudioAttributes attributes = new AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build();
        int gain = intent.getBooleanExtra("duck", false)
            ? AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK : AudioManager.AUDIOFOCUS_GAIN;
        AudioManager audio = getSystemService(AudioManager.class);
        focus = new AudioFocusRequest.Builder(gain).setAudioAttributes(attributes)
            .setOnAudioFocusChangeListener(change -> {}).build();
        int granted = audio.requestAudioFocus(focus);
        try {
            player = new MediaPlayer();
            player.setAudioAttributes(attributes);
            player.setDataSource(this, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE));
            player.setLooping(true); player.prepare(); player.start();
        } catch (Exception error) { stop(); throw new RuntimeException(error); }
        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL); content.setPadding(40, 120, 40, 40);
        TextView label = new TextView(this);
        label.setText("Competing audio test\nFocus result: " + granted + "\nMode: "
            + (gain == AudioManager.AUDIOFOCUS_GAIN ? "full focus" : "ducking"));
        label.setTextSize(24); content.addView(label);
        Button done = new Button(this); done.setText("Stop competing audio");
        done.setOnClickListener(view -> finish()); content.addView(done);
        setContentView(content);
    }

    private void stop() {
        if (player != null) { player.release(); player = null; }
        if (focus != null) { getSystemService(AudioManager.class).abandonAudioFocusRequest(focus); focus = null; }
    }
    @Override public void onDestroy() { stop(); super.onDestroy(); }
}
