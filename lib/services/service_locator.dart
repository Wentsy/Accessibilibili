import 'package:PiliPlus/services/audio_handler.dart';
import 'package:PiliPlus/services/audio_session.dart';

VideoPlayerServiceHandler? videoPlayerServiceHandler;
AudioSessionHandler? audioSessionHandler;

Future<void> setupServiceLocator() async {
  final audio = await initAudioService();
  videoPlayerServiceHandler = audio;

  // The constructor starts the mixable iOS session and observes errors.
  // Playback awaits the same readiness future in setActive. Do not block
  // the first semantics frame on a second activation of the audio route.
  audioSessionHandler = AudioSessionHandler();
}
