
import React from 'react';
import { useAuth } from './hooks/useAuth';
import LoginPage from './components/LoginPage';
// FIX: The component is not default exported, so it should be a named import.
import DashboardPage from './components/DashboardPage';

const App: React.FC = () => {
  const { user } = useAuth();

  return (
    <div className="min-h-screen bg-gray-50">
      {user ? <DashboardPage /> : <LoginPage />}
    </div>
  );
};

export default App;