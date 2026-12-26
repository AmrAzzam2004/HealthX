import pandas as pd
import joblib
import os

class MedicalDiseasePredictor:
    def __init__(self, model_path=os.path.join(os.path.dirname(os.path.abspath(__file__)), "ml_models", "medical_model_bundle.pkl")):
        """
        Initialize the predictor by loading the model bundle.
        """
        bundle = joblib.load(model_path)
        self.model = bundle['model']
        self.scaler = bundle['scaler']
        self.label_encoder = bundle['label_encoder']
        self.feature_columns = bundle['feature_columns']

    def preprocess_input(self, input_data: dict) -> pd.DataFrame:
        """
        Preprocess the input dictionary and return a DataFrame ready for prediction.
        """
        # Handle gender one-hot encoding manually
        gender = input_data.get('gender', 'Male')
        input_row = input_data.copy()
        input_row['gender_Male'] = 1 if gender == 'Male' else 0
        input_row['gender_Female'] = 1 if gender == 'Female' else 0
        input_row.pop('gender', None)

        # Convert to DataFrame and align columns
        df_input = pd.DataFrame([input_row])
        df_input = df_input.reindex(columns=self.feature_columns, fill_value=0)

        return df_input

    def predict(self, input_data: dict) -> str:
        """
        Predict the disease given the input data.

        Args:
            input_data (dict): Dictionary of input features

        Returns:
            str: Predicted disease label
        """
        df_input = self.preprocess_input(input_data)
        scaled_input = self.scaler.transform(df_input)
        prediction_encoded = self.model.predict(scaled_input)
        prediction_label = self.label_encoder.inverse_transform(prediction_encoded)
        return prediction_label[0]
