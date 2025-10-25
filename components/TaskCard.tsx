
import React from 'react';
import { Order, OrderStatus } from '../types';
import StatusBadge from './StatusBadge';
import { MapPinIcon, ClockIcon, PackageIcon, UserIcon, PlayCircleIcon, CheckCircleIcon, XCircleIcon, CalendarIcon, CameraIcon } from './icons';

interface TaskCardProps {
  order: Order;
  onStatusUpdate: (orderId: string, status: OrderStatus) => void;
  onPostpone: (orderId: string) => void;
}

const TaskCard: React.FC<TaskCardProps> = ({ order, onStatusUpdate, onPostpone }) => {
  const renderActions = () => {
    const canBePostponed = order.status === OrderStatus.PENDING || order.status === OrderStatus.IN_PROGRESS;

    return (
      <div className="flex items-center gap-2">
        <div className="flex-grow">
          {order.status === OrderStatus.PENDING && (
            <button
              onClick={() => onStatusUpdate(order.id, OrderStatus.IN_PROGRESS)}
              className="flex items-center justify-center w-full px-4 py-2 text-sm font-semibold text-black bg-[#F5D64C] rounded-lg hover:bg-[#E0C13B] transition-colors"
            >
              <PlayCircleIcon className="w-4 h-4 mr-2" /> Start Delivery
            </button>
          )}
          {order.status === OrderStatus.IN_PROGRESS && (
            <div className="grid grid-cols-2 gap-2">
              <button
                onClick={() => onStatusUpdate(order.id, OrderStatus.DELIVERED)}
                className="flex items-center justify-center w-full px-4 py-2 text-sm font-semibold text-white bg-green-600 rounded-lg hover:bg-green-700 transition-colors"
              >
                <CheckCircleIcon className="w-4 h-4 mr-2" /> Delivered
              </button>
              <button
                onClick={() => onStatusUpdate(order.id, OrderStatus.FAILED)}
                className="flex items-center justify-center w-full px-4 py-2 text-sm font-semibold text-white bg-red-600 rounded-lg hover:bg-red-700 transition-colors"
              >
                <XCircleIcon className="w-4 h-4 mr-2" /> Failed
              </button>
            </div>
          )}
        </div>
        {canBePostponed && (
          <button 
            onClick={() => onPostpone(order.id)}
            className="flex-shrink-0 flex items-center justify-center px-4 py-2 text-sm font-semibold text-gray-700 bg-gray-200 rounded-lg hover:bg-gray-300 transition-colors"
            title="Postpone Delivery"
          >
            <CalendarIcon className="w-4 h-4" />
          </button>
        )}
      </div>
    );
  };

  return (
    <div className="bg-white rounded-xl shadow-md overflow-hidden transition-shadow hover:shadow-lg">
      <div className="p-4 sm:p-5">
        <div className="flex justify-between items-start">
          <div>
            <p className="text-sm font-semibold text-yellow-600">{order.id}</p>
          </div>
          <StatusBadge status={order.status} />
        </div>

        <div className="mt-4 border-t border-gray-100 pt-4 space-y-4 text-sm text-gray-600">
          {/* FROM */}
          <div>
            <p className="font-semibold text-gray-500 text-xs uppercase tracking-wider">From</p>
            <div className="flex items-start mt-1">
              <MapPinIcon className="w-4 h-4 mr-3 text-gray-400 flex-shrink-0 mt-0.5" />
              <a href={`https://maps.google.com/?q=${encodeURIComponent(`${order.pickupAddress}, ${order.pickupCity}`)}`} target="_blank" rel="noopener noreferrer" className="hover:text-yellow-600 hover:underline">
                  {order.pickupAddress}, {order.pickupCity}
              </a>
            </div>
            <div className="flex items-center mt-1 ml-7">
              <ClockIcon className="w-4 h-4 mr-3 text-gray-400 flex-shrink-0" />
              <span>Pickup: {order.pickupWindow}</span>
            </div>
          </div>

          {/* TO */}
          <div>
            <p className="font-semibold text-gray-500 text-xs uppercase tracking-wider">To</p>
            <div className="flex items-center mt-1">
                <UserIcon className="w-4 h-4 mr-3 text-gray-400 flex-shrink-0" />
                <span className="font-bold text-gray-800 text-base">{order.recipientName}</span>
            </div>
            <div className="flex items-start mt-1 ml-7">
              <MapPinIcon className="w-4 h-4 mr-3 text-gray-400 flex-shrink-0 mt-0.5" />
              <a href={`https://maps.google.com/?q=${encodeURIComponent(`${order.address}, ${order.city}`)}`} target="_blank" rel="noopener noreferrer" className="hover:text-yellow-600 hover:underline">
                  {order.address}, {order.city}
              </a>
            </div>
            <div className="flex items-center mt-1 ml-7">
              <ClockIcon className="w-4 h-4 mr-3 text-gray-400 flex-shrink-0" />
              <span>Delivery: {order.deliveryWindow}</span>
            </div>
            <div className="flex items-center mt-1 ml-7">
              <PackageIcon className="w-4 h-4 mr-3 text-gray-400 flex-shrink-0" />
              <span>{order.items.length} item{order.items.length > 1 ? 's' : ''}</span>
            </div>
          </div>
        </div>
        
        {order.failureReason && (
          <div className="mt-4 border-t border-gray-100 pt-3">
              <p className="text-xs font-semibold text-red-600 flex items-center"><XCircleIcon className="w-3 h-3 mr-1.5" /> Failure Reason:</p>
              <p className="text-sm text-gray-700 mt-1 pl-4">{order.failureReason}</p>
          </div>
        )}

        {order.proofOfDeliveryUrl && (
            <div className="mt-4 border-t border-gray-100 pt-3">
              <p className="text-xs font-semibold text-green-600 flex items-center"><CameraIcon className="w-3 h-3 mr-1.5" /> Proof of Delivery:</p>
              <img src={order.proofOfDeliveryUrl} alt={`Proof for ${order.id}`} className="mt-2 rounded-lg max-h-48 w-auto border" />
            </div>
        )}

        {(order.status === OrderStatus.PENDING || order.status === OrderStatus.IN_PROGRESS) && (
            <div className="mt-4 border-t border-gray-100 pt-4">
                {renderActions()}
            </div>
        )}
      </div>
    </div>
  );
};

export default TaskCard;