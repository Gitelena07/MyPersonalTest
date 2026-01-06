import { LightningElement, api } from 'lwc';
import attachPdf from '@salesforce/apex/InvoicePDFController.attachPdfToOpportunity';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { CloseActionScreenEvent } from 'lightning/actions';

export default class InvoiceGenerator extends LightningElement {
    // internal variable
    _recordId;
    
    // Flag to prevent for being run twice
    isExecuting = false;

    // get/set - catch ID
    @api 
    set recordId(value) {
        this._recordId = value;
        console.log('LWC: ID obtained via Setter:', value);
        
        // If the ID has arrived and we haven't started the process yet - start  
        if (this._recordId && !this.isExecuting) {
            this.generateInvoice();
        }
    }
    
    get recordId() {
        return this._recordId;
    }

    // if the ID arrived before teh component was loaded
    connectedCallback() {
        if (this._recordId && !this.isExecuting) {
            this.generateInvoice();
        } else {
            console.log('LWC: connectedCallback сработал, но ID пока нет...');
        }
    }

    generateInvoice() {
        this.isExecuting = true; // blocking restart
        console.log('LWC: Вызываем Apex для ID:', this._recordId);

        attachPdf({ oppId: this._recordId })
            .then(() => {
                console.log('LWC: Успех!');
                this.showToast('Success', 'Invoice created successfully!', 'success');
                
                // to see the success and close it
                setTimeout(() => {
                    this.closeAction();
                    // window.location.reload(); 
                }, 1500);
            })
            .catch(error => {
                console.error('LWC: Ошибка Apex:', error);
                let message = 'Unknown error';
                if (error && error.body && error.body.message) {
                    message = error.body.message;
                }
                this.showToast('Error', message, 'error');
                this.closeAction(); // Close even if there is an error
            });
    }

    showToast(title, message, variant) {
        const event = new ShowToastEvent({
            title: title,
            message: message,
            variant: variant
        });
        this.dispatchEvent(event);
    }

    closeAction() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }
}