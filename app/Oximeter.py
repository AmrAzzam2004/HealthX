import time
import random

class Oximeter:
    def __init__(self, normal_min=95, normal_max=100):
        """
        Initialize oximeter with normal SpO2 range
        Default normal values: 95%-100%
        """
        self.NORMAL_MIN = normal_min
        self.NORMAL_MAX = normal_max
        # self.current_spo2 = None # Not needed for direct value check
        # self.reading_stable = False # Not needed for direct value check

    def _read_sensor(self):
        """Simulate sensor reading (replace with actual hardware reading)
           This method is part of the old simulation logic and won't be used for real data processing.
        """
        return random.randint(90, 100)  # Simulated SpO2 reading

    def take_reading(self, duration=5):
        """
        Simulate taking readings for specified duration (seconds)
        Returns: "Normal" or "Abnormal"
        This method is part of the old simulation logic and won't be used for real data processing.
        """
        readings = []
        start_time = time.time()

        while time.time() - start_time < duration:
            spo2 = self._read_sensor()
            readings.append(spo2)
            # print(f"Simulated SpO2 Reading: {spo2}%") 
            time.sleep(1)

        # current_spo2 = readings[-1]
        # reading_stable = (max(readings) - min(readings)) <= 2
        # if not reading_stable:
        #     return "Abnormal"
        # if self.NORMAL_MIN <= current_spo2 <= self.NORMAL_MAX:
        #     return "Normal"
        return "Abnormal" # Fallback for simulated method

    def check_value(self, spo2_value):
        """
        Checks a given SpO2 value against the normal range.
        Returns: "Normal" or "Abnormal"
        """
        if spo2_value is None:
            return "Unknown" # Or handle as an error/abnormal
        if self.NORMAL_MIN <= spo2_value <= self.NORMAL_MAX:
            return "Normal"
        else:
            return "Abnormal"

# Example usage:
if __name__ == "__main__":
    oximeter = Oximeter()
    # Example with direct value check
    real_spo2_reading = 98
    status = oximeter.check_value(real_spo2_reading)
    print(f"Real SpO2: {real_spo2_reading}%, Status: {status}")

    real_spo2_reading_low = 92
    status_low = oximeter.check_value(real_spo2_reading_low)
    print(f"Real SpO2: {real_spo2_reading_low}%, Status: {status_low}")

    # Old simulation method (for reference, not for use with real data)
    # simulated_status = oximeter.take_reading(duration=2)
    # print(f"Simulated Reading Status: {simulated_status}")

