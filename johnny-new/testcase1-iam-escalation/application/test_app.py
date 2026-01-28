"""
Unit tests for Flask application
Tests the health check, info, and root endpoints
"""

import pytest
import json
from app import app


@pytest.fixture
def client():
    """Create a test client for the Flask application."""
    app.config['TESTING'] = True
    app.config['ENV'] = 'testing'
    with app.test_client() as client:
        yield client


def test_health_endpoint(client):
    """Test that the /health endpoint returns HTTP 200 and correct JSON."""
    response = client.get('/health')
    
    assert response.status_code == 200
    
    data = json.loads(response.data)
    assert 'status' in data
    assert data['status'] == 'healthy'
    assert 'timestamp' in data
    assert 'service' in data


def test_info_endpoint(client):
    """Test that the /api/info endpoint returns HTTP 200 and correct JSON."""
    response = client.get('/api/info')
    
    assert response.status_code == 200
    
    data = json.loads(response.data)
    assert 'application' in data
    assert 'version' in data
    assert 'environment' in data
    assert 'timestamp' in data
    assert data['environment'] == 'testing'


def test_root_endpoint(client):
    """Test that the / endpoint returns HTTP 200 and correct JSON."""
    response = client.get('/')
    
    assert response.status_code == 200
    
    data = json.loads(response.data)
    assert 'message' in data
    assert 'endpoints' in data
    assert '/health' in str(data['endpoints'])


def test_not_found_endpoint(client):
    """Test that accessing a non-existent endpoint returns HTTP 404."""
    response = client.get('/nonexistent')
    
    assert response.status_code == 404
    
    data = json.loads(response.data)
    assert 'error' in data
    assert data['error'] == 'Not Found'


def test_health_endpoint_json_content_type(client):
    """Test that the /health endpoint returns JSON content type."""
    response = client.get('/health')
    
    assert response.content_type == 'application/json'


def test_info_endpoint_contains_all_fields(client):
    """Test that /api/info endpoint contains all expected fields."""
    response = client.get('/api/info')
    data = json.loads(response.data)
    
    required_fields = ['application', 'version', 'environment', 
                      'build_id', 'timestamp', 'aws_region', 'python_version']
    
    for field in required_fields:
        assert field in data, f"Missing required field: {field}"
