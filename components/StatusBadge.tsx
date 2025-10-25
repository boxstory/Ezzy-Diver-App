
import React from 'react';
import { OrderStatus } from '../types';

interface StatusBadgeProps {
  status: OrderStatus;
}

const StatusBadge: React.FC<StatusBadgeProps> = ({ status }) => {
  const statusStyles: { [key in OrderStatus]: string } = {
    [OrderStatus.PENDING]: 'bg-yellow-100 text-yellow-800',
    [OrderStatus.IN_PROGRESS]: 'bg-amber-100 text-amber-800',
    [OrderStatus.DELIVERED]: 'bg-green-100 text-green-800',
    [OrderStatus.FAILED]: 'bg-red-100 text-red-800',
    [OrderStatus.POSTPONED]: 'bg-gray-100 text-gray-800',
  };

  return (
    <span
      className={`px-2.5 py-0.5 text-xs font-semibold rounded-full ${statusStyles[status]}`}
    >
      {status}
    </span>
  );
};

export default StatusBadge;