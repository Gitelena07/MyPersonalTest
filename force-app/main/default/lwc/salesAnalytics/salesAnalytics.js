import { LightningElement, api, track, wire } from 'lwc';
import getAccountAnalytics from '@salesforce/apex/AccountAnalyticsController.getAccountAnalytics';
import getOppProducts from '@salesforce/apex/AccountAnalyticsController.getOppProducts';

const OPP_COLUMNS = [
    { label: 'Opportunity Name', fieldName: 'nameUrl', type: 'url', typeAttributes: { label: { fieldName: 'name' }, target: '_blank' }, hideDefaultActions: true },
    { label: 'Created Date', fieldName: 'createdDate', type: 'date', hideDefaultActions: true },
    { label: 'Close Date', fieldName: 'closeDate', type: 'date', hideDefaultActions: true },
    { label: 'Amount', fieldName: 'amount', type: 'currency', typeAttributes: { currencyCode: 'USD' }, hideDefaultActions: true },
    { type: 'button-icon', typeAttributes: { iconName: 'utility:preview', name: 'show_products', title: 'Show Products' }, fixedWidth: 50 }
];

const PROD_COLUMNS = [
    { label: 'Product Name', fieldName: 'ProductName', type: 'text' },
    { label: 'Quantity', fieldName: 'Quantity', type: 'number' },
    { label: 'Unit Price', fieldName: 'UnitPrice', type: 'currency' },
    { label: 'Total Price', fieldName: 'TotalPrice', type: 'currency' }
];

export default class SalesAnalytics extends LightningElement {
    @api recordId;
    
    @track accounts = [];
    @track isLoading = true;
    @track error;
    
    columns = OPP_COLUMNS;
    productColumns = PROD_COLUMNS;
    
    searchKey = '';
    minAmount = null;
    pageNumber = 1;
    pageSize = 10;
    
    isModalOpen = false;
    @track products = [];
    productsCache = new Map();
    
    searchTimeout;


    // --- Data loading (manually controlled) ---
    loadData() {
        this.isLoading = true; // show spinner
        this.error = undefined; // reset the error

        // Passing all parameters to Apex
        getAccountAnalytics({ 
            recordId: this.recordId, // It may be null if we are on Tab
            searchKey: this.searchKey, 
            minAmount: this.minAmount,
            pageNumber: this.pageNumber,
            pageSize: this.pageSize 
        })
        .then(result => {
            this.accounts = result;
            this.isLoading = false;
        })
        .catch(error => {
            this.error = error;
            this.accounts = [];
            this.isLoading = false;
            console.error('Error loading accounts:', JSON.stringify(error));
        });
    }
    
    connectedCallback() {
        this.loadData(); // Loading data on first opening
    }

    // --- Handlers ---
    handleSearchChange(event) {
        window.clearTimeout(this.searchTimeout);
        const key = event.target.value;
        
        this.searchTimeout = setTimeout(() => {
            this.searchKey = key;
            this.pageNumber = 1; // reset to the first page when searching
            this.loadData(); // Loading data after input
        }, 300);
    }
    
    handleAmountChange(event) {
        window.clearTimeout(this.searchTimeout);
        const val = event.target.value;
        
        this.searchTimeout = setTimeout(() => {
            // Convert a string to a number. If empty, then null.
            this.minAmount = val ? parseFloat(val) : null;
            this.pageNumber = 1; 
            
            console.log('JS: Sending Min Amount to Apex:', this.minAmount);
            this.loadData();
        }, 300);
    }
    
    handlePrev() {
        if (this.pageNumber > 1) {
            this.pageNumber--;
            this.loadData();
        }
    }
    
    handleNext() {
        // Check that there are the following records so as not to go beyond the limits
        if (this.accounts && this.accounts.length === this.pageSize) {
            this.pageNumber++;
            this.loadData();
        }
    }
    
    // --- Modal ---
    async handleRowAction(event) {
        const action = event.detail.action;
        const row = event.detail.row;
        
        if (action.name === 'show_products') {
            await this.openProductsModal(row.id);
        }
    }
    
    async openProductsModal(oppId) {
        this.isModalOpen = true;
        this.products = [];
        this.isLoading = true;
        
        if (this.productsCache.has(oppId)) {
            this.products = this.productsCache.get(oppId);
            this.isLoading = false;
        } else {
            try {
                const result = await getOppProducts({ oppId });
                this.productsCache.set(oppId, result);
                this.products = result;
            } catch (error) {
                console.error('Error loading products:', error);
                this.products = [];
            } finally {
                this.isLoading = false;
            }
        }
    }
    
    closeModal() {
        this.isModalOpen = false;
        // Clear products when closing, so that when opening, they can be reload if the data has changed.
        this.products = []; 
    }
    
    // --- get for UI ---
    get showFilters() { return !this.recordId; }
    get showPagination() { return !this.recordId; }
    get isFirstPage() { return this.pageNumber === 1; }
    get isNoData() { return !this.isLoading && (!this.accounts || this.accounts.length === 0); }
}

