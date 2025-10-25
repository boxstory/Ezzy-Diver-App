import React, { useState, useEffect, useMemo, useCallback } from 'react';
// FIX: Use GoogleGenAI instead of the deprecated GoogleGenerativeAI.
import { GoogleGenAI, Type } from "@google/genai";
import { Order, OrderStatus } from '../types';
import { api } from '../services/api';
import { useAuth } from '../hooks/useAuth';
import TaskCard from './TaskCard';
import Header from './Header';
import { EzzyLogo } from './icons';


type FilterType = 'Assigned' | 'Completed' | 'Report';
type DateFilterType = 'Today' | 'Yesterday' | 'Last 3 Days' | 'This Week' | 'Custom';
type ViewType = 'list' | 'about' | 'terms';


const AboutPage: React.FC<{onBack: () => void}> = ({ onBack }) => (
    <div className="bg-white p-6 rounded-lg shadow-md">
        <h1 className="text-2xl font-bold text-gray-800 mb-4">About EZZY Delivery</h1>
        <p className="text-gray-600 mb-4">
            EZZY Delivery is a forward-thinking logistics partner dedicated to providing seamless, reliable, and efficient delivery services. Our motto, "WAY WISHES REACH YOU," represents our commitment to connecting businesses with their customers through timely and careful handling of every package.
        </p>
        <p className="text-gray-600 mb-4">
            Our app for drivers is designed to streamline the delivery process, providing all the necessary information at your fingertips. From assigned tasks to delivery confirmation, EZZY makes every step of the journey easier.
        </p>
        <button onClick={onBack} className="text-yellow-600 hover:text-yellow-800 font-semibold">
            &larr; Back to Dashboard
        </button>
    </div>
);

const TermsPage: React.FC<{ onBack: () => void }> = ({ onBack }) => (
    <div className="bg-white p-6 rounded-lg shadow-md">
        <h1 className="text-2xl font-bold text-gray-800 mb-4">Terms of Service</h1>
        <div className="prose prose-sm max-w-none text-gray-600">
            <p>Welcome to EZZY Delivery. By using our driver application, you agree to these terms of service.</p>
            <ol>
                <li><strong>Driver Responsibilities:</strong> You agree to handle all packages with care, follow the specified delivery instructions, and complete deliveries within the designated timeframes.</li>
                <li><strong>Vehicle Maintenance:</strong> You are responsible for ensuring your delivery vehicle is in safe, working condition and properly insured.</li>
                <li><strong>Confidentiality:</strong> All customer and order information is confidential and must not be shared.</li>
                <li><strong>Conduct:</strong> We expect all drivers to maintain a professional and courteous demeanor when interacting with customers and the public.</li>
            </ol>
        </div>
        <button onClick={onBack} className="mt-4 text-yellow-600 hover:text-yellow-800 font-semibold">
            &larr; Back to Dashboard
        </button>
    </div>
);

const ReportGenerator: React.FC<{ orders: Order[], onBack: () => void }> = ({ orders, onBack }) => {
    const [report, setReport] = useState('');
    const [isLoading, setIsLoading] = useState(false);

    const generateReport = async () => {
        setIsLoading(true);
        setReport('');

        const completedOrders = orders.filter(o => o.status === OrderStatus.DELIVERED || o.status === OrderStatus.FAILED);
        
        if (completedOrders.length === 0) {
            setReport("No completed orders found for the selected period to generate a report.");
            setIsLoading(false);
            return;
        }

        const prompt = `
            Generate a concise end-of-day report for a delivery driver. Here is the list of completed (delivered or failed) orders:
            ${JSON.stringify(completedOrders, null, 2)}
            
            The report should summarize the following:
            - Total number of deliveries attempted.
            - Number of successful deliveries.
            - Number of failed deliveries.
            - A brief list of any issues or reasons for failed deliveries.
            - Conclude with a positive sign-off.
        `;

        try {
            // FIX: Use GoogleGenAI instead of the deprecated GoogleGenerativeAI.
            const ai = new GoogleGenAI({ apiKey: process.env.API_KEY as string });
            const response = await ai.models.generateContent({
                model: 'gemini-2.5-flash',
                contents: prompt,
            });
            setReport(response.text);
        } catch (error) {
            console.error("Error generating report:", error);
            setReport("Sorry, I was unable to generate the report at this time. Please check your API key and try again.");
        } finally {
            setIsLoading(false);
        }
    };
    
    return (
        <div className="bg-white p-6 rounded-lg shadow-md">
            <h1 className="text-2xl font-bold text-gray-800 mb-4">Generate Report</h1>
            <p className="text-gray-600 mb-4">
                Click the button below to generate a summary of your completed deliveries for the selected time period.
            </p>
            <button 
                onClick={generateReport}
                disabled={isLoading}
                className="flex items-center justify-center w-full px-4 py-2 text-sm font-semibold text-black bg-[#F5D64C] rounded-lg hover:bg-[#E0C13B] transition-colors disabled:bg-yellow-300 disabled:cursor-not-allowed"
            >
                {isLoading ? 'Generating...' : 'Generate Daily Summary'}
            </button>
            {report && (
                <div className="mt-6 border-t pt-4">
                    <h2 className="text-lg font-semibold text-gray-800">Your Report:</h2>
                    <pre className="mt-2 p-4 bg-gray-50 rounded-md text-sm text-gray-700 whitespace-pre-wrap font-sans">{report}</pre>
                </div>
            )}
             <button onClick={onBack} className="mt-4 text-yellow-600 hover:text-yellow-800 font-semibold">
                &larr; Back to Dashboard
            </button>
        </div>
    );
};

const ProofOfDeliveryModal: React.FC<{ 
    order: Order | null; 
    onClose: () => void; 
    onSave: (orderId: string, url: string) => void;
}> = ({ order, onClose, onSave }) => {
    const [proofImage, setProofImage] = useState<string | null>(null);

    const handleFileChange = (e: React.ChangeEvent<HTMLInputElement>) => {
        if (e.target.files && e.target.files[0]) {
            const file = e.target.files[0];
            const reader = new FileReader();
            reader.onloadend = () => {
                setProofImage(reader.result as string);
            };
            reader.readAsDataURL(file);
        }
    };

    if (!order) return null;

    return (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center p-4 z-50">
            <div className="bg-white p-6 rounded-lg shadow-xl w-full max-w-sm">
                <h2 className="text-lg font-bold mb-4">Proof of Delivery for {order.id}</h2>
                <p className="mb-4 text-sm text-gray-600">Please upload a photo as proof of delivery.</p>
                <input type="file" accept="image/*" className="mb-4 w-full text-sm file:mr-4 file:py-2 file:px-4 file:rounded-full file:border-0 file:text-sm file:font-semibold file:bg-yellow-50 file:text-yellow-700 hover:file:bg-yellow-100" onChange={handleFileChange} />
                {proofImage && <img src={proofImage} alt="Proof preview" className="max-h-40 rounded-md mb-4 mx-auto" />}
                <div className="flex justify-end gap-2">
                    <button onClick={onClose} className="px-4 py-2 bg-gray-200 rounded-md text-sm font-medium hover:bg-gray-300">Cancel</button>
                    <button 
                        onClick={() => proofImage && onSave(order.id, proofImage)} 
                        disabled={!proofImage}
                        className="px-4 py-2 bg-green-600 text-white rounded-md text-sm font-medium hover:bg-green-700 disabled:bg-green-300 disabled:cursor-not-allowed"
                    >
                        Save
                    </button>
                </div>
            </div>
        </div>
    );
};

const FailureReasonModal: React.FC<{ order: Order | null; onClose: () => void; onSave: (orderId: string, reason: string) => void }> = ({ order, onClose, onSave }) => {
    const [reason, setReason] = useState('');
    if (!order) return null;
    return (
         <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center p-4 z-50">
            <div className="bg-white p-6 rounded-lg shadow-xl w-full max-w-sm">
                <h2 className="text-lg font-bold mb-4">Reason for Failed Delivery of {order.id}</h2>
                <textarea value={reason} onChange={e => setReason(e.target.value)} className="w-full border rounded-md p-2 h-24" placeholder="e.g., Recipient not home..."></textarea>
                <div className="flex justify-end gap-2 mt-4">
                    <button onClick={onClose} className="px-4 py-2 bg-gray-200 rounded-md text-sm font-medium hover:bg-gray-300">Cancel</button>
                    <button 
                        onClick={() => onSave(order.id, reason)}
                        disabled={!reason.trim()}
                        className="px-4 py-2 bg-red-600 text-white rounded-md text-sm font-medium hover:bg-red-700 disabled:bg-red-300 disabled:cursor-not-allowed"
                    >
                        Save
                    </button>
                </div>
            </div>
        </div>
    );
};

const PostponeModal: React.FC<{ order: Order | null, onClose: () => void, onSave: (orderId: string, date: string, time: string) => void }> = ({ order, onClose, onSave }) => {
    const [newDate, setNewDate] = useState('');
    const [newTime, setNewTime] = useState('');

    if (!order) return null;

    const today = new Date().toISOString().split('T')[0];

    return (
        <div className="fixed inset-0 bg-black bg-opacity-50 flex items-center justify-center p-4 z-50">
            <div className="bg-white p-6 rounded-lg shadow-xl w-full max-w-sm">
                <h2 className="text-lg font-bold mb-4">Postpone Delivery for {order.id}</h2>
                <div className="space-y-4">
                    <input type="date" value={newDate} onChange={e => setNewDate(e.target.value)} min={today} className="w-full border rounded-md p-2" />
                    <input type="time" value={newTime} onChange={e => setNewTime(e.target.value)} className="w-full border rounded-md p-2" />
                </div>
                <div className="flex justify-end gap-2 mt-4">
                    <button onClick={onClose} className="px-4 py-2 bg-gray-200 rounded-md text-sm font-medium hover:bg-gray-300">Cancel</button>
                    <button 
                        onClick={() => onSave(order.id, newDate, newTime)} 
                        disabled={!newDate || !newTime}
                        className="px-4 py-2 bg-blue-600 text-white rounded-md text-sm font-medium hover:bg-blue-700 disabled:bg-blue-300 disabled:cursor-not-allowed"
                    >
                        Reschedule
                    </button>
                </div>
            </div>
        </div>
    );
};

const DashboardPage: React.FC = () => {
    const { user } = useAuth();
    const [orders, setOrders] = useState<Order[]>([]);
    const [isLoading, setIsLoading] = useState(true);
    const [error, setError] = useState<string | null>(null);

    const [activeFilter, setActiveFilter] = useState<FilterType>('Assigned');
    const [view, setView] = useState<ViewType>('list');

    const [modalState, setModalState] = useState<{
        proof?: Order | null;
        failure?: Order | null;
        postpone?: Order | null;
    }>({});
    
    const fetchOrders = useCallback(async () => {
        setIsLoading(true);
        try {
            const fetchedOrders = await api.getOrders();
            setOrders(fetchedOrders);
        } catch (err) {
            setError('Failed to fetch orders.');
        } finally {
            setIsLoading(false);
        }
    }, []);

    useEffect(() => {
        fetchOrders();
    }, [fetchOrders]);
    
    const handleStatusUpdate = async (orderId: string, status: OrderStatus) => {
        if (status === OrderStatus.DELIVERED) {
            setModalState({ proof: orders.find(o => o.id === orderId) });
        } else if (status === OrderStatus.FAILED) {
            setModalState({ failure: orders.find(o => o.id === orderId) });
        } else {
            try {
                const updatedOrder = await api.updateOrderStatus(orderId, status);
                setOrders(prev => prev.map(o => o.id === orderId ? updatedOrder : o));
            } catch (err) {
                console.error("Failed to update status", err);
            }
        }
    };
    
    const handlePostponeClick = (orderId: string) => {
        setModalState({ postpone: orders.find(o => o.id === orderId) });
    };

    const handleSaveProof = async (orderId: string, url: string) => {
        const updatedOrder = await api.addProofOfDelivery(orderId, url);
        setOrders(prev => prev.map(o => o.id === orderId ? updatedOrder : o));
        setModalState({});
    };

    const handleSaveFailure = async (orderId: string, reason: string) => {
        const updatedOrder = await api.addOrderFailureReason(orderId, reason);
        setOrders(prev => prev.map(o => o.id === orderId ? updatedOrder : o));
        setModalState({});
    };

    const handleSavePostpone = async (orderId: string, date: string, time: string) => {
        const updatedOrder = await api.postponeOrder(orderId, date, time);
        setOrders(prev => prev.map(o => o.id === orderId ? updatedOrder : o));
        setModalState({});
    };

    const filteredOrders = useMemo(() => {
        switch (activeFilter) {
            case 'Assigned':
                return orders.filter(o => o.status === OrderStatus.PENDING || o.status === OrderStatus.IN_PROGRESS || o.status === OrderStatus.POSTPONED);
            case 'Completed':
                return orders.filter(o => o.status === OrderStatus.DELIVERED || o.status === OrderStatus.FAILED);
            default:
                return orders;
        }
    }, [orders, activeFilter]);

    const renderContent = () => {
        if (isLoading) return <div className="text-center p-8">Loading orders...</div>;
        if (error) return <div className="text-center p-8 text-red-500">{error}</div>;

        switch(view) {
            case 'about':
                return <AboutPage onBack={() => setView('list')} />;
            case 'terms':
                return <TermsPage onBack={() => setView('list')} />;
            case 'list':
                if (activeFilter === 'Report') {
                    const completedOrders = orders.filter(o => o.status === OrderStatus.DELIVERED || o.status === OrderStatus.FAILED);
                    return <ReportGenerator orders={completedOrders} onBack={() => setActiveFilter('Completed')} />;
                }
                return (
                    <div className="space-y-4">
                        {filteredOrders.length > 0 ? (
                            filteredOrders.map(order => <TaskCard key={order.id} order={order} onStatusUpdate={handleStatusUpdate} onPostpone={handlePostponeClick}/>)
                        ) : (
                            <p className="text-gray-500 text-center py-4">No orders to display for this filter.</p>
                        )}
                    </div>
                );
        }
    }
    
    return (
        <>
            <Header user={user} />
            <main className="max-w-4xl mx-auto p-4 sm:p-6 lg:p-8">
                <div className="flex justify-between items-center mb-6">
                    <div className="flex space-x-1 bg-gray-200 rounded-lg p-1">
                        {(['Assigned', 'Completed', 'Report'] as FilterType[]).map(filter => (
                            <button key={filter} onClick={() => setActiveFilter(filter)} className={`px-4 py-1.5 text-sm font-medium rounded-md transition-colors ${activeFilter === filter ? 'bg-white text-gray-900 shadow' : 'text-gray-600 hover:bg-gray-300'}`}>
                                {filter}
                            </button>
                        ))}
                    </div>
                     <div className="flex space-x-4 text-sm">
                        <button onClick={() => setView('about')} className="text-gray-600 hover:text-gray-900">About</button>
                        <button onClick={() => setView('terms')} className="text-gray-600 hover:text-gray-900">Terms</button>
                    </div>
                </div>

                {renderContent()}

            </main>
            
            <ProofOfDeliveryModal order={modalState.proof} onClose={() => setModalState({})} onSave={handleSaveProof} />
            <FailureReasonModal order={modalState.failure} onClose={() => setModalState({})} onSave={handleSaveFailure} />
            <PostponeModal order={modalState.postpone} onClose={() => setModalState({})} onSave={handleSavePostpone} />

            <footer className="max-w-4xl mx-auto px-4 sm:px-6 lg:p-8 text-center pb-8">
                 <EzzyLogo className="h-8 w-auto mx-auto" />
                 <p className="mt-2 text-xs text-gray-400">EZZY Delivery | WAY WISHES REACH YOU</p>
            </footer>
        </>
    )
};

export default DashboardPage;