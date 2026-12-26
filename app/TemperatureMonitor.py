import time
import random

class TemperatureMonitor:
    def __init__(self, normal_min=36.1, normal_max=37.2):
        """
        Initialize temperature monitor with normal range
        Default normal values: 36.1 C - 37.2 C
        """
        self.NORMAL_MIN = normal_min
        self.NORMAL_MAX = normal_max
        # self.current_temp = None # Not needed if we check direct values
        # self.reading_stable = False # Not needed for direct value check

    def _read_sensor(self):
        """Simulate sensor reading (replace with actual hardware reading)
           This method is part of the old simulation logic and won't be used for real data processing.
        """
        return round(random.uniform(35.0, 39.0), 2)  # Simulated temp reading

    def take_reading(self, duration=5):
        """
        Simulate taking readings for specified duration (seconds)
        Returns: "Normal" or "Abnormal"
        This method is part of the old simulation logic and won't be used for real data processing.
        """
        readings = []
        start_time = time.time()

        while time.time() - start_time < duration:
            temp = self._read_sensor()
            readings.append(temp)
            # print(f"Simulated Temperature Reading: {temp} C") 
            time.sleep(1)

        # current_temp = readings[-1]
        # reading_stable = (max(readings) - min(readings)) <= 0.2
        # if not reading_stable:
        #     return "Abnormal"
        # if self.NORMAL_MIN <= current_temp <= self.NORMAL_MAX:
        #     return "Normal"
        return "Abnormal" # Fallback for simulated method

    def check_value(self, temperature_value):
        """
        Checks a given temperature value against the normal range.
        Returns: "Normal" or "Abnormal"
        """
        if temperature_value is None:
            return "Unknown" # Or handle as an error/abnormal
        if self.NORMAL_MIN <= temperature_value <= self.NORMAL_MAX:
            return "Normal"
        else:
            return "Abnormal"

# Example usage:
if __name__ == "__main__":
    temp_monitor = TemperatureMonitor()
    # Example with direct value check
    real_temp_reading = 36.5
    status = temp_monitor.check_value(real_temp_reading)
    print(f"Real Temp: {real_temp_reading} C, Status: {status}")

    real_temp_reading_high = 38.0
    status_high = temp_monitor.check_value(real_temp_reading_high)
    print(f"Real Temp: {real_temp_reading_high} C, Status: {status_high}")

    # Old simulation method (for reference, not for use with real data)
    # simulated_status = temp_monitor.take_reading(duration=2)
    # print(f"Simulated Reading Status: {simulated_status}")

