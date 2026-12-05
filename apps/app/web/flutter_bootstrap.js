// Flutter Web Bootstrap Loader
// This script loads the Flutter engine and initializes the app

(function() {
  'use strict';

  // Configuration
  const config = {
    // Entry point
    entrypoint: 'main.dart.js',
    
    // Service worker for offline support
    serviceWorker: {
      enabled: true,
      scope: './'
    },
    
    // Loading configuration
    loading: {
      timeout: 30000,
      retryAttempts: 3
    }
  };

  // Load the Flutter engine
  function loadFlutter() {
    return new Promise((resolve, reject) => {
      // Check if Flutter is already loaded
      if (window.flutterEngine) {
        resolve(window.flutterEngine);
        return;
      }

      // Load the main.dart.js script
      const script = document.createElement('script');
      script.src = config.entrypoint;
      script.onload = () => {
        // Wait for flutterEngine to be available
        const checkEngine = setInterval(() => {
          if (window.flutterEngine) {
            clearInterval(checkEngine);
            resolve(window.flutterEngine);
          }
        }, 100);
        
        // Timeout fallback
        setTimeout(() => {
          clearInterval(checkEngine);
          reject(new Error('Flutter engine failed to initialize'));
        }, config.loading.timeout);
      };
      script.onerror = () => reject(new Error('Failed to load Flutter app'));
      document.head.appendChild(script);
    });
  }

  // Initialize the app
  async function initializeApp() {
    try {
      // Show loading indicator
      showLoading('جاري تهيئة التطبيق...');
      
      // Load Flutter engine
      await loadFlutter();
      
      // Initialize the Flutter app
      if (window.flutterEngine && window.flutterEngine.runApp) {
        await window.flutterEngine.runApp();
      }
      
      // Hide loading
      hideLoading();
      
      console.log('Al-Rif Al-Masry app initialized successfully');
    } catch (error) {
      console.error('Failed to initialize app:', error);
      showError('فشل تهيئة التطبيق: ' + error.message);
    }
  }

  // Loading UI helpers
  function showLoading(message) {
    const loadingEl = document.getElementById('loading');
    if (loadingEl) {
      const text = loadingEl.querySelector('span');
      if (text) text.textContent = message;
      loadingEl.style.display = 'flex';
    }
  }

  function hideLoading() {
    const loadingEl = document.getElementById('loading');
    if (loadingEl) {
      loadingEl.style.display = 'none';
    }
  }

  function showError(message) {
    hideLoading();
    const app = document.getElementById('app');
    if (app) {
      app.innerHTML = `
        <div style="display:flex;flex-direction:column;align-items:center;justify-content:center;height:100vh;direction:rtl;padding:24px;background:#F5F0E8;">
          <div style="width:80px;height:80px;border:4px solid #FFCDD2;border-top-color:#B71C1C;border-radius:50%;animation:spin 1s linear infinite;margin-bottom:16px;"></div>
          <h2 style="color:#B71C1C;margin-bottom:16px;text-align:center;">خطأ في التحميل</h2>
          <p style="color:#666;text-align:center;max-width:400px;">${message}</p>
          <button onclick="location.reload()" style="margin-top:24px;padding:12px 24px;background:#2E7D32;color:white;border:none;border-radius:8px;font-size:16px;font-weight:600;">إعادة المحاولة</button>
        </div>
      `;
    }
  }

  // Auto-initialize when DOM is ready
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', initializeApp);
  } else {
    initializeApp();
  }

  // Export for manual initialization if needed
  window.AlRifApp = {
    initialize: initializeApp,
    config: config
  };
})();