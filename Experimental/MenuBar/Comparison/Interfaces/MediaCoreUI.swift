// Compile-time declarations only. The comparison links the OS implementation.
public enum WaveformState {
    public enum SamplingMode { case unavailable }
    case playing(mode: SamplingMode), paused
}
