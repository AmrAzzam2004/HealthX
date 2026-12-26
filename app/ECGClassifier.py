import numpy as np
import joblib
from scipy.signal import resample, find_peaks, medfilt
import os

class ECGClassifier:
    """
    ECG arrhythmia detection system.
    """
    SAMPLE_RATE = 125   # Hz, the rate of the MIT-BIH training data and of the device
    BEAT_LENGTH = 187   # samples per beat expected by the model
    # Tallest peak must be this many times the typical deviation of the signal to count as ECG.
    # Measured on simulated ECG (>= 18 with noise, drift, 45-140 BPM) vs pure noise (<= 8).
    MIN_PEAK_TO_SPREAD = 12
    
    def __init__(self, model_filename="ecg_arrhythmia_rf_model.pkl", sample_rate=500, buffer_seconds=5, beat_duration=0.02):
        # Construct the full path to the model file
        # Assuming ECGClassifier.py is in the 'app' directory and model is also in 'app'
        current_dir = os.path.dirname(os.path.abspath(__file__))
        model_path = os.path.join(current_dir, "ml_models", model_filename)
        
        try:
            self.model = joblib.load(model_path)
        except FileNotFoundError:
            print(f"Error: Model file not found at {model_path}")
            # Try relative path as a fallback, as it was in the original structure
            try:
                self.model = joblib.load(model_filename) # Original behavior
                print(f"Loaded model from relative path: {model_filename}")
            except Exception as e:
                print(f"Failed to load model from relative path as well: {e}")
                self.model = None # Ensure model is None if loading fails
        except Exception as e:
            print(f"Error loading model {model_path}: {e}")
            self.model = None

        self.sample_rate = sample_rate
        self.buffer_seconds = buffer_seconds
        self.samples_per_buffer = int(sample_rate * buffer_seconds)
        self.beat_duration = beat_duration
        self.samples_per_beat = int(sample_rate * beat_duration)
        
        self.class_names = {
            0: "Normal Sinus Rhythm",
            1: "Supraventricular Ectopic Beat",
            2: "Ventricular Ectopic Beat", 
            3: "Fusion Beat",
            4: "Unknown Beat"
        }
    
    def _resample_beat(self, beat):
        """Resample beat to 187 samples (model input size)"""
        return resample(beat, 187)
    
    def get_classification_name(self, class_num):
        return self.class_names.get(class_num, "Invalid Class")
    
    def get_classification_status(self, class_num):
        if class_num == 0:
            return "Normal"
        elif 1 <= class_num <= 3: # Assuming classes 1, 2, 3 are abnormal
            return "Abnormal"
        elif class_num == 4: # Assuming class 4 is Unknown/Unclassifiable
            return "Unknown"
        return "Invalid Class" # Should not happen if class_num is from model

    def process_data(self, ecg_data):
        """
        Process raw ECG data (assumed to be a longer segment for beat detection)
        and return predictions.
        This method might be for continuous data streams.
        """
        if not self.model:
            print("Model not loaded, cannot process data.")
            return [], []
            
        # Ensure ecg_data is a numpy array
        ecg_data_np = np.array(ecg_data)
        if ecg_data_np.ndim == 0 or ecg_data_np.size == 0:
            print("ECG data is empty or not valid.")
            return [], []

        beats = []
        for i in range(0, len(ecg_data_np), self.samples_per_beat):
            if i + self.samples_per_beat <= len(ecg_data_np):
                beat = ecg_data_np[i:i+self.samples_per_beat]
                beats.append(beat)
        
        if not beats:
            print("No beats extracted from ECG data.")
            return [], []
            
        beats_resampled = np.array([self._resample_beat(b) for b in beats])
        
        predictions = self.model.predict(beats_resampled)
        
        abnormal_beats = [
            {
                "beat_index": i, 
                "class_code": int(pred), # Ensure it's a Python int for JSON
                "class_name": self.get_classification_name(pred), 
                "status": self.get_classification_status(pred)
            }
            for i, pred in enumerate(predictions)
            if self.get_classification_status(pred) == "Abnormal" # Only report abnormal ones
        ]
        
        return predictions, abnormal_beats

    def _beats(self, ecg):
        """
        Cut an ECG window into beats the same way the training data (MIT-BIH, Kachuee et al. 2018) was made:
        scale the window to 0-1, find the R peaks, take 1.2 x the median R-R interval starting at each
        R peak, and pad with zeros to 187 samples. The signal must be sampled at 125 Hz.
        """
        x = np.asarray(ecg, dtype=float)
        value_range = x.max() - x.min()
        if value_range == 0:
            return []

        # Find R peaks on a copy without slow baseline drift (0.6 s moving median removed).
        flat = x - medfilt(x, 75)
        spread = np.median(np.abs(flat - np.median(flat))) or 1e-9
        if (flat.max() - np.median(flat)) / spread < self.MIN_PEAK_TO_SPREAD:
            return []   # no peak stands out from the noise: no real ECG (e.g. loose electrode)
        flat = (flat - flat.min()) / (flat.max() - flat.min())
        # R peaks: tall, sharp maxima at least 0.3 s apart (max ~200 BPM)
        peaks, _ = find_peaks(flat, height=0.6, prominence=0.4, distance=int(0.3 * self.SAMPLE_RATE))

        # Beats are cut from the original signal, scaled to 0-1 like the training data
        x = (x - x.min()) / value_range
        if len(peaks) < 2:
            return []
        length = min(int(1.2 * np.median(np.diff(peaks))), self.BEAT_LENGTH)
        beats = []
        for p in peaks:
            if p + length <= len(x):
                beat = np.zeros(self.BEAT_LENGTH)
                beat[:length] = x[p:p + length]
                beats.append(beat)
        return beats

    def classify_ecg(self, ecg_samples):
        """
        Classify every complete heartbeat in an ECG window (raw ADC values at 125 Hz, at least 3 s long).
        The window counts as Abnormal if any beat is classified as an ectopic or fusion beat.
        """
        def result(code, class_name, status, advice, beat_counts=None):
            return {
                "prediction_code": code,
                "class_name": class_name,
                "status": status,
                "is_abnormal": status == "Abnormal",
                "beats": beat_counts or {},
                "suggestions": [{"type": "Cardiac Rhythm", "finding": class_name, "advice": advice}],
            }

        if not self.model:
            return result(-1, "Error: Model not loaded", "Error", "The ECG model could not be loaded on the server.")

        beats = self._beats(ecg_samples)
        if not beats:
            return result(-1, "No heartbeat detected", "Unknown",
                          "No clear heartbeats were found in this recording. Check that the electrodes are attached.")

        predictions = [int(p) for p in self.model.predict(np.array(beats))]
        counts = {self.get_classification_name(c): predictions.count(c) for c in sorted(set(predictions))}
        abnormal = [c for c in predictions if self.get_classification_status(c) == "Abnormal"]
        total = len(predictions)

        if abnormal:
            code = max(set(abnormal), key=abnormal.count)
            name = self.get_classification_name(code)
            advice = (f"{len(abnormal)} of {total} heartbeats were classified as {name}. "
                      "Consider consulting a healthcare professional for further evaluation.")
            return result(code, name, "Abnormal", advice, counts)
        code = max(set(predictions), key=predictions.count)
        if code == 0:
            return result(0, self.get_classification_name(0), "Normal",
                          f"All {total} heartbeats look normal. Maintain a healthy lifestyle.", counts)
        return result(code, self.get_classification_name(code), "Unknown",
                      "ECG classification is undetermined. Further checks might be needed if symptoms persist.", counts)
