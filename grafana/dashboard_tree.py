"""Replace one string value throughout a dashboard JSON tree."""


def replace_string(value, old, new):
    if isinstance(value, dict):
        return {key: replace_string(item, old, new) for key, item in value.items()}
    if isinstance(value, list):
        return [replace_string(item, old, new) for item in value]
    return new if value == old else value
