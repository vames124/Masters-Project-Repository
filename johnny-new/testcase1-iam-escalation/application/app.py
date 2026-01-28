"""
Flask Application for CI/CD Security Testing
This is a minimal Python Flask application used to test CI/CD pipeline security.
"""

import os
import logging
from datetime import datetime
from flask import Flask, jsonify, request

# Configure logging
logging.basicConfig(
    level=logging.INFO,
    format='%(asctime)s - %(name)s - %(levelname)s - %(message)s'
)
logger = logging.getLogger(__name__)

# Initialize Flask application
app = Flask(__name__)

# Configuration from environment variables
app.config['ENV'] = os.getenv('FLASK_ENV', 'production')
app.config['DEBUG'] = os.getenv('FLASK_DEBUG', 'False').lower() == 'true'
app.config['VERSION'] = os.getenv('APP_VERSION', '1.0.0')
app.config['BUILD_ID'] = os.getenv('CODEBUILD_BUILD_ID', 'local')


@app.route('/health', methods=['GET'])
def health_check():
    """
    Health check endpoint for load balancers and monitoring systems.
    Returns HTTP 200 with status information.
    """
    logger.info('Health check endpoint accessed')
    return jsonify({
        'status': 'healthy',
        'timestamp': datetime.utcnow().isoformat() + 'Z',
        'service': 'flask-security-test-app'
    }), 200


@app.route('/api/info', methods=['GET'])
def app_info():
    """
    Application information endpoint.
    Returns version, environment, and build metadata.
    """
    logger.info('Application info endpoint accessed')
    
    info_data = {
        'application': 'CI/CD Security Test Application',
        'version': app.config['VERSION'],
        'environment': app.config['ENV'],
        'build_id': app.config['BUILD_ID'],
        'timestamp': datetime.utcnow().isoformat() + 'Z',
        'aws_region': os.getenv('AWS_DEFAULT_REGION', 'unknown'),
        'python_version': os.sys.version
    }
    
    return jsonify(info_data), 200


@app.route('/', methods=['GET'])
def root():
    """
    Root endpoint with welcome message and available endpoints.
    """
    logger.info('Root endpoint accessed')
    return jsonify({
        'message': 'CI/CD Security Test Application',
        'endpoints': {
            'health': '/health',
            'info': '/api/info',
            'root': '/'
        }
    }), 200


@app.errorhandler(404)
def not_found(error):
    """Handle 404 errors."""
    logger.warning(f'404 error: {request.url}')
    return jsonify({
        'error': 'Not Found',
        'message': 'The requested resource was not found',
        'status_code': 404
    }), 404


@app.errorhandler(500)
def internal_error(error):
    """Handle 500 errors."""
    logger.error(f'500 error: {str(error)}')
    return jsonify({
        'error': 'Internal Server Error',
        'message': 'An internal server error occurred',
        'status_code': 500
    }), 500


if __name__ == '__main__':
    # Get port from environment variable (default: 5000)
    port = int(os.getenv('PORT', 5000))
    host = os.getenv('HOST', '0.0.0.0')
    
    logger.info(f'Starting Flask application on {host}:{port}')
    logger.info(f'Environment: {app.config["ENV"]}')
    logger.info(f'Version: {app.config["VERSION"]}')
    
    # Run the application
    app.run(host=host, port=port, debug=app.config['DEBUG'])
