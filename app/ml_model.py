import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import train_test_split
from sklearn.preprocessing import StandardScaler

# Example Training Data (Replace this with real patient data)
# Each row: [ecg, pulse_rate, temperature]
X_train = np.array([
    [0.5, 72, 36.5], [0.7, 80, 37.0], [1.2, 90, 38.2],  # Normal cases
    [2.5, 120, 40.0], [3.0, 130, 41.0], [4.0, 140, 42.0]  # Abnormal cases
])

# Labels: 0 = Normal, 1 = Abnormals
y_train = np.array([0, 0, 0, 1, 1, 1])

# Standardize the data
scaler = StandardScaler()
X_train = scaler.fit_transform(X_train)

# Train the ML model
model = RandomForestClassifier(n_estimators=100, random_state=42)
model.fit(X_train, y_train)  

def preprocess_data(ecg, pulse_rate, temperature):
    # Convert input to numpy array
    input_data = np.array([[ecg, pulse_rate, temperature]])
    
    # Standardize using the same scaler
    input_data = scaler.transform(input_data)
    
    return input_data

def analyze_sensor_data(ecg, pulse_rate, temperature):
    # Preprocess input data
    input_data = preprocess_data(ecg, pulse_rate, temperature)

    # Predict using the trained ML model
    prediction = model.predict(input_data)

    return {
        "is_abnormal": bool(prediction[0]),  # 1 = abnormal, 0 = normal
        "message": "Abnormal heartbeat detected" if prediction[0] else "Normal"
    }
