import axios from 'axios';
import { attachRuntimeBaseUrl } from '@/config/runtimeConfig';

const axiosBlob = attachRuntimeBaseUrl(
	axios.create({
		// Configuration
		timeout: 30000,
		responseType:"blob"
	})
);

axiosBlob.interceptors.request.use(config => {
	const authToken = localStorage.getItem('authToken');
	if (authToken) {
		config.headers.Authorization = `Bearer ${authToken}`;
	}
	return config;
});


export default axiosBlob;